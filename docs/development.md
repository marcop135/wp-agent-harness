# Development

## Requirements

| Tool | Why | Notes |
|------|-----|-------|
| Docker + Compose v2 | runs WordPress and MariaDB | Docker Desktop on macOS/Windows, Docker Engine on Linux |
| Git | clone | |
| Bash | the `./bin` commands | Git Bash on Windows, the system shell elsewhere |
| curl | health and MCP checks | ships with Git Bash and macOS |
| Claude Code, Cursor, or Codex | one selected CLI for agent test layer 4 | not needed for layers 0-3 |
| jq | setup, status, and the test suite | `brew install jq` · `apt install jq` · `winget install jqlang.jq` |

## Daily loop

```bash
./bin/start                  # bring the stack up
# Work through your connected Claude Code, Cursor, or Codex agent.
./bin/status                 # when something looks wrong
./bin/test                   # client-neutral checks before committing
./bin/stop                   # done for the day
```

`./bin/setup` is safe to re-run at any time. It reconciles the running site
with `.env` and never destroys content.

## Commands

| Command | What it does |
|---------|--------------|
| `./bin/setup` | Check prerequisites, create `.env`, build, start, install and configure WordPress, issue the Application Password, verify. Idempotent. |
| `./bin/start` | Start the services and wait for health. |
| `./bin/stop` | Stop the services. Volumes and content survive. |
| `./bin/reset` | **Destructive.** Remove containers, both volumes and the stored credential, then rebuild. Asks first; `--yes` skips the prompt, `--no-setup` skips the rebuild. Run `./bin/connect` afterwards: the Application Password is new. |
| `./bin/status` | Health of containers, WordPress, abilities, the MCP endpoint and the Claude Code registration. |
| `./bin/logs` | Docker logs. `-f wordpress` follows one service; `--debug` shows WordPress's PHP debug log. |
| `./bin/test` | Client-neutral layers 0-3. Add `--agent codex`, `--agent claude-code`, or `--agent cursor` for layer 4. `repo`, `smoke`, `integration`, or `agent` selects a suite. |
| `./bin/connect` | Register MCP with Claude Code. `--remove` unregisters. `--print` shows the URL, header and `WORDPRESS_MCP_BASIC_AUTH` export for Codex and Cursor (no Claude needed). |
| `./bin/wp` | WP-CLI inside the container, e.g. `./bin/wp ability list`. |
| `./bin/seed` | Add demo content for the example prompts: pages, posts, a draft to restructure, and images with missing alt text. `--remove` deletes exactly what it added. |
| `./bin/audit` | Write abilities agents have called, newest first, from MS WP Abilities' audit log. A count shows more entries; `--json` prints the raw log. |
| `./bin/ability-gate` | The write approval gate, run by the Claude Code and Cursor hooks ([security.md](security.md#the-approval-gate)). `classify <ability>` prints `read` or `write`. |

`make help` lists the same commands as Make targets.

## URLs

| | |
|---|---|
| Site | `http://localhost:8080` |
| Admin | `http://localhost:8080/wp-admin/` |
| REST API | `http://localhost:8080/wp-json/` |
| MCP endpoint | `http://localhost:8080/wp-json/mcp/mcp-adapter-default-server` |

All bound to `127.0.0.1`. To change the port, set `WP_PORT` in `.env` and run
`./bin/start`; no reinstall needed.

## Configuration

Every setting is a variable in `.env` (git-ignored). `.env.example` is the
tracked template: `./bin/setup` copies it and replaces each `CHANGE_ME` with a
random secret. The ones you are most likely to change:

| Variable | Default | Purpose |
|----------|---------|---------|
| `WP_PORT` | `8080` | host port for WordPress, bound to `127.0.0.1` |
| `DB_PORT` | `3307` | host port for MariaDB, bound to `127.0.0.1` |
| `WP_THEME` | `twentytwentyfive` | installed and activated by setup |
| `WP_SITE_TITLE` | `WP Agent Harness` | site title |
| `WP_ADMIN_USER` | `admin` | development administrator login |
| `WP_PUBLISHER_USER` | `agent-publisher` | login for `./bin/connect --role publisher`, created on first use |
| `WP_ADMIN_PASSWORD` | generated | **wp-admin** password, not the MCP credential |
| `MCP_SERVER_NAME` | `wordpress` | name Claude Code registers the server under |
| `COMPOSE_PROJECT_NAME` | `wp-agent-harness` | Docker Compose project and volume prefix |

Image tags, plugin pins and the Application Password label are documented
inline in [`.env.example`](../.env.example). Current pins: [Versions](#versions).

## Testing

```bash
./bin/test                         # client-neutral layers 0-3
./bin/test --agent codex           # layers 0-4 with the selected CLI
./bin/test agent --agent codex     # selected-agent layer 4 only
./bin/test repo                    # repository checks, no Docker
```

| Layer | File | Checks |
|-------|------|--------|
| 0 Repository | `tests/repo.sh` | `.gitignore`, no secrets tracked, scripts parse, documented files tracked, pins in this file match `.env.example`, loopback bindings, approval gate decisions |
| 1 Infrastructure | `tests/smoke.sh` | Compose config, services, health, loopback ports, `.env` |
| 2 WordPress / Abilities | `tests/smoke.sh` | WordPress ≥ 6.9, plugins at pinned versions, abilities registered, `wp ability run` |
| 3 MCP protocol | `tests/integration.sh` | Auth, session lifecycle, tool discovery and execution, content cycle, gate against the plugin's policy table, audit log |
| 4 Selected agent | `tests/agent.sh` | Claude Code, Cursor, or Codex calls MCP; WP-CLI independently checks the database |

Before merge or release, layers 0-3 and one explicitly selected agent CLI must pass.
Replace `codex` above with `claude-code` or `cursor` to select another client.
A missing CLI, exhausted quota, or failed MCP call fails the selected test; there is no automatic fallback.
`--skip-agent` runs only layers 0-3; `--skip-claude` remains a compatibility alias.
`./bin/test claude-code` remains an alias for `./bin/test agent --agent claude-code`.

Agent tests use only the local WordPress MCP server and uniquely named draft pages.
CLI configuration and auth files are temporary and restricted to the test process.
Codex disables shell execution and pre-approves only the local adapter execution tool.
Claude Code omits the interactive project hook; Cursor uses a temporary MCP workspace.
WP-CLI verifies the draft, read-back, edit, and trash, then deletes the test page.
No client-specific run is required in CI; the selected-client result is recorded in the PR.

## WP-CLI, without MCP

`./bin/wp` is WP-CLI inside the container, running as `www-data`. It skips MCP
entirely: if something works here but not through the agent, the problem is the
transport or the credential.

```bash
./bin/wp plugin list
./bin/wp post list --post_type=page
./bin/wp option get permalink_structure
./bin/wp db query 'SELECT COUNT(*) FROM wp_posts;'
```

The abilities:

```bash
./bin/wp ability list
./bin/wp ability list --fields=name,label
./bin/wp ability get core/get-site-info
./bin/wp ability can-run core/get-site-info --user=admin
./bin/wp ability validate <name> --input='{"title":"Test"}'  # <name>: create-post's full name from the list
./bin/wp ability run core/get-site-info --user=admin
./bin/wp ability category list
```

`wp ability run` takes `--input=<json>`, `--input=-` for stdin, or
`--<field>=<value>` flags for simple inputs. In wp-admin, **Tools → WP
Abilities** shows the same list with the MCP-public flag and input schema per
ability, and flags what a plugin update added or removed since your last visit.

A throwaway database snapshot:

```bash
./bin/wp db export - > tmp/snapshot.sql       # tmp/ is git-ignored
docker compose exec -T wordpress wp db import - < tmp/snapshot.sql
```

A shell in the container: `docker compose exec wordpress bash`.

## Speaking MCP by hand

What the agent sees, step by step:

```bash
ENDPOINT=http://localhost:8080/wp-json/mcp/mcp-adapter-default-server
CREDS="admin:$(cat .secrets/application-password)"

# 1. initialize, and keep the session ID
SESSION=$(curl -sS -D - -o /dev/null -X POST "$ENDPOINT" --user "$CREDS" \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}' \
  | grep -i '^mcp-session-id:' | cut -d' ' -f2 | tr -d '\r')

# 2. announce readiness
curl -sS -X POST "$ENDPOINT" --user "$CREDS" \
  -H 'Content-Type: application/json' -H "Mcp-Session-Id: $SESSION" \
  -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'

# 3. list the three meta-tools
curl -sS -X POST "$ENDPOINT" --user "$CREDS" \
  -H 'Content-Type: application/json' -H "Mcp-Session-Id: $SESSION" \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' | jq

# 4. execute an ability
curl -sS -X POST "$ENDPOINT" --user "$CREDS" \
  -H 'Content-Type: application/json' -H "Mcp-Session-Id: $SESSION" \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mcp-adapter-execute-ability","arguments":{"ability_name":"core/get-site-info","parameters":{}}}}' | jq

# 5. end the session
curl -sS -X DELETE "$ENDPOINT" --user "$CREDS" -H "Mcp-Session-Id: $SESSION"
```

`tests/lib.sh` wraps the same sequence in about twenty lines. The STDIO
transport skips HTTP and authentication, which tells an adapter failure from a
request failure:

```bash
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}' \
  | ./bin/wp mcp-adapter serve --user=admin --server=mcp-adapter-default-server
./bin/wp mcp-adapter list
```

## Working on plugin or theme source

The install lives in the `wp_data` volume ([why](architecture.md#design-decisions)).
To edit your own plugin or theme from the host, bind-mount just that directory
with a Compose override, which Compose merges automatically:

```yaml
# docker-compose.override.yml   (git-ignored)
services:
  wordpress:
    volumes:
      - ./src/my-plugin:/var/www/html/wp-content/plugins/my-plugin
```

```bash
mkdir -p src/my-plugin
./bin/start
./bin/wp plugin activate my-plugin
```

`./bin/reset` still works: the bind-mounted directory is yours, not the
volume's. For one-off file copies:

```bash
docker compose cp wordpress:/var/www/html/wp-content/themes/twentytwentyfive ./tmp/
docker compose cp ./tmp/patched-file.php wordpress:/var/www/html/wp-content/themes/twentytwentyfive/
```

## Debugging PHP

`WP_DEBUG` and `WP_DEBUG_LOG` are on. `WP_DEBUG_DISPLAY` is off, so notices go
to the log instead of corrupting REST responses.

```bash
./bin/logs --debug          # wp-content/debug.log
./bin/logs --debug 500      # last 500 lines
./bin/logs -f wordpress     # Apache and PHP output
```

The MCP Adapter logs through `ErrorLogMcpErrorHandler`, so adapter errors land
in the same debug log.

## Versions

| Component | Version | Source |
|-----------|---------|--------|
| WordPress | 7.1.4 | `wordpress:7.1.4-php8.3-apache` |
| PHP | 8.3 | same image |
| Apache | 2.4 | same image |
| MariaDB | 11.8.9 | `mariadb:11.8.9` |
| WP-CLI | 2.12.0 | GitHub release phar, SHA-512 verified |
| `wp-cli/ability-command` | 1.0.4 | GitHub release tarball, SHA-256 verified (`WP_CLI_ABILITY_COMMAND_SHA256`) |
| MCP Adapter | 0.7.2 | GitHub release ZIP, SHA-256 verified (`MCP_ADAPTER_SHA256`) |
| MS WordPress Abilities | 1.14.0 | GitHub release ZIP, SHA-256 verified (`MS_WP_ABILITIES_SHA256`) |
| Twenty Twenty-Five | 1.5 | wordpress.org |
| MCP protocol | 2025-11-25 | negotiated default; the adapter also serves 2026-07-28, and 2025-06-18 / 2024-11-05 clients still connect via the 2025-11-25 schema |

Pins live in [`.env.example`](../.env.example). To bump them, see
[Updating dependencies](#updating-dependencies).

## Dependencies

Nothing tracks a moving upstream branch; every pin is a variable in `.env` and
`.env.example`. Only **two** WordPress plugins run on the site.

| Component | Role | How it gets here | Licence | Pin |
|-----------|------|------------------|---------|-----|
| **MCP Adapter** | Exposes abilities over MCP | Plugin, GitHub release ZIP at `./bin/setup` (also on [wordpress.org](https://wordpress.org/plugins/mcp-adapter/); this repo pins the GitHub ZIP) | GPL-2.0-or-later | `MCP_ADAPTER_VERSION` |
| **MS WordPress Abilities** | Registers site-management abilities | Plugin, GitHub release ZIP at `./bin/setup` | GPL-2.0-or-later | `MS_WP_ABILITIES_VERSION` |
| **WP-CLI** | CLI inside the container | Phar in the image build | MIT | `WP_CLI_VERSION` |
| **wp-cli/ability-command** | `wp ability` diagnostic path (not MCP) | Tarball in the image build | MIT | `WP_CLI_ABILITY_COMMAND_VERSION` |
| **WordPress** | The site | Official Docker image | GPL-2.0-or-later | `WORDPRESS_IMAGE` |
| **MariaDB** | Database | Official Docker image | GPL-2.0-or-later | `MARIADB_IMAGE` |
| **Twenty Twenty-Five** | Default theme | wordpress.org via setup | GPL-2.0-or-later | `WP_THEME` |
| **WordPress agent skills** | Agent procedures (blocks, themes, Abilities, …) | **Vendored** under `.claude/skills/` | GPL-2.0-or-later | manual refresh (below) |

`ability-command` is a WP-CLI package in the image, not a plugin. The agent
skills are the only upstream source tree committed to this repository.

## Updating dependencies

| Variable | Source | Find the new version |
|----------|--------|----------------------|
| `MCP_ADAPTER_VERSION` / `MCP_ADAPTER_SHA256` | GitHub release ZIP | `gh release list --repo WordPress/mcp-adapter`; recompute the ZIP's SHA-256 |
| `MS_WP_ABILITIES_VERSION` / `MS_WP_ABILITIES_SHA256` | GitHub release ZIP | `gh release list --repo <owner/repo>` (repository in [NOTICE](../NOTICE)); recompute SHA-256 |
| `WORDPRESS_IMAGE` | Docker Hub | `docker run --rm --entrypoint printenv wordpress:7.1-php8.3-apache WORDPRESS_VERSION` |
| `MARIADB_IMAGE` | Docker Hub | the MariaDB LTS line |
| `WP_CLI_VERSION` | GitHub release phar | `gh release list --repo wp-cli/wp-cli` |
| `WP_CLI_ABILITY_COMMAND_VERSION` / `WP_CLI_ABILITY_COMMAND_SHA256` | GitHub release tarball | `gh release list --repo wp-cli/ability-command`; recompute SHA-256 |
| `WP_THEME` | wordpress.org | `./bin/wp theme update twentytwentyfive` |

### Runtime plugins and image pins

```bash
# 1. edit both files so a fresh clone gets the same version
$EDITOR .env .env.example

# 2. reconcile the running site
./bin/setup

# 3. prove it still works
./bin/test
./bin/test agent --agent codex
```

| Change | Needs |
|--------|-------|
| Plugin version | `./bin/setup` only: `wp-provision` reinstalls in place when the installed version differs from the pin |
| Image or WP-CLI | `./bin/setup` only: it rebuilds the image |
| `WORDPRESS_IMAGE` | also `./bin/wp core update --version=<x.y.z>` (or `./bin/reset`), because core lives in the `wp_data` volume |
| MariaDB major version | `./bin/reset`: the data directory format changes |

Both plugins currently need WordPress 6.9+ and PHP 7.4+; check a new upstream
version's requirements before pinning it. `tests/smoke.sh` asserts ability names
from the pinned MS WP Abilities release, so an upstream rename fails it on
purpose.

### Agent skills (vendored)

Not `.env` variables: one committed tree under `.claude/skills/`, with a
`.agents/skills/<name>` link per skill. Refresh them deliberately, keep the curated list, and add no
Playground or `@wordpress/env` skills (this stack is Docker Compose + MCP). See
[claude-code.md](claude-code.md#wordpress-agent-skills).

```bash
npx skills add WordPress/agent-skills \
  --skill wordpress-router \
  --skill wp-project-triage \
  --skill wp-block-development \
  --skill wp-block-themes \
  --skill wp-patterns \
  --skill wp-plugin-development \
  --skill wp-rest-api \
  --skill wp-wpcli-and-ops \
  --skill wp-abilities-api \
  --skill wp-abilities-audit \
  --skill wp-abilities-verify
```

Commit `.claude/skills/`; a new skill also gets its `.agents/skills/<name>` link.

## Reuse as a template

Click **Use this template** on GitHub, then change three values in `.env`:

```bash
COMPOSE_PROJECT_NAME=my-project   # Docker project and volume prefix
WP_PORT=8081                      # and DB_PORT, if 3307 is taken
WP_SITE_TITLE=My Project
```

Then run `./bin/setup` and connect a client: `./bin/connect && claude` for
Claude Code, [codex.md](codex.md) for Codex, `./bin/connect --print` for
Cursor's MCP settings. Detail: [claude-code.md](claude-code.md).

## Changing this repository

Checks to run before proposing a change, and the conventions the scripts
follow: [CONTRIBUTING.md](../CONTRIBUTING.md).
