# Architecture

Requests travel from your agent through the MCP Adapter and Abilities API to
WordPress. The agent runs on the host; WordPress and MariaDB run in Docker on
`127.0.0.1`.

## The whole picture

```mermaid
flowchart TB
  subgraph Host["Host machine"]
    Agent["Your agent<br/>Claude Code · Codex · Grok Build · Cursor"]
    Gate{"Approval gate<br/>Claude Code, Grok Build, Cursor"}
    CLI["./bin/wp<br/>WP-CLI"]
  end
  subgraph WPC["wordpress container: Apache 2.4 + mod_php 8.3"]
    MCP["MCP Adapter 0.7.3<br/>HttpTransport · three meta-tools<br/>sessions in user meta"]
    API["WordPress Abilities API<br/>core since 6.9"]
    MS["MS WP Abilities 1.17.1<br/>29 abilities"]
    Core["core/* abilities<br/>get-site-info · get-user-info · get-environment-info"]
    WP["WordPress 7.2.0 core + REST API<br/>Twenty Twenty-Five · content · media<br/>plugins · themes · site configuration"]
  end
  DB[("db container<br/>MariaDB 11.8.10<br/>volume &lt;project&gt;_db_data")]

  Agent --> Gate
  Gate -->|"POST /wp-json/mcp/mcp-adapter-default-server<br/>127.0.0.1:8080, Basic auth, Mcp-Session-Id"| MCP
  MCP --> API
  API --> MS
  API --> Core
  MS --> WP
  Core --> WP
  WP --> DB
  CLI -.->|"docker compose exec, bypasses MCP"| API
```

Codex has no gate hook; its own approval policy applies. `./bin/wp ability list` reaches
the Abilities API without MCP, which makes it the diagnostic path
([development.md](development.md#speaking-mcp-by-hand)).

## Components

### Your agent

Runs on the host, never in Docker.

- **Claude Code**: `./bin/connect` registers the endpoint as an HTTP MCP server
  in the **local** scope: per project, stored in `~/.claude.json`, outside this
  repository, so the credential never gets near Git. See
  [claude-code.md](claude-code.md).
- **Codex**: `.codex/config.toml`, auth from the environment. See
  [codex.md](codex.md).
- **Approval gate**: `bin/ability-gate`, wired by `.claude/settings.json`
  (`PreToolUse`) and `.cursor/hooks.json` (`beforeMCPExecution`). Reads pass;
  every write ability and every confirmation-tool call asks you first. See
  [approval-gate.md](approval-gate.md).

### MCP Adapter

Installed from the pinned GitHub release ZIP, which bundles its Composer
dependencies (`automattic/jetpack-autoloader`, `wordpress/php-mcp-schema`). A
Git checkout would need `composer install` first. On load it creates its
**default server**:

| | |
|---|---|
| Server ID | `mcp-adapter-default-server` |
| Route | `/wp-json/mcp/mcp-adapter-default-server` |
| Transport | HTTP (MCP Streamable HTTP) |
| Auth | logged-in WordPress user with `read` |

### WordPress Abilities API

In core since WordPress 6.9. `wp_register_ability()` registers an ability with
an input schema, an output schema, a permission callback and an execute
callback. **Abilities are private by default**: MCP only sees one whose
`meta.public` or `meta.mcp.public` is `true`.

### MS WP Abilities

Registers **29** abilities in its own namespace and opts **3** core
abilities into MCP visibility: **32** in total. It also records every write
call in an audit log, which `./bin/audit` prints.

```
posts/pages   get-posts get-pages get-post-meta get-post-types create-post
              preview-post-update apply-post-update patch-post-content trash-post
taxonomy      get-categories get-tags create-term
media         get-media update-media-meta request-media-upload
users         get-users
site          get-site-settings get-menus get-custom-css update-custom-css
plugins       get-plugins install-plugin activate-plugin update-plugin
themes        get-themes update-theme
updates       get-available-updates
REST bridge   rest-get rest-write
core          core/get-site-info core/get-user-info core/get-environment-info
```

`./bin/wp ability list` prints the live list. Trust it over this table.
What each one does, and which ones ask first: [abilities.md](abilities.md).

### WordPress

WordPress 7.2.0 runs on PHP 8.3 with the stock **Twenty Twenty-Five** block theme,
installed from wordpress.org. Agents can inspect and extend it.

`docker/wordpress/bin/wp-provision` installs and configures it inside the
container. It checks every item before changing it, so re-running
`./bin/setup` creates no duplicate users, plugins or settings and destroys no
content.

The official entrypoint generates `wp-config.php` once, with
`WORDPRESS_CONFIG_EXTRA` adding:

```php
define( 'WP_ENVIRONMENT_TYPE', 'local' );   // makes Application Passwords available over HTTP
define( 'WP_HOME', getenv( 'WORDPRESS_SITE_URL' ) ?: 'http://localhost:8080' );
define( 'WP_SITEURL', WP_HOME );
define( 'WP_DEBUG_LOG', true );
define( 'WP_DEBUG_DISPLAY', false );
define( 'FS_METHOD', 'direct' );            // plugin/theme installs without FTP credentials
define( 'AUTOMATIC_UPDATER_DISABLED', true );
```

- `WP_HOME` reads the environment at runtime: after changing `WP_PORT` in
  `.env`, recreating the container is enough. No reinstall.
- Permalinks are `/%postname%/`: `/wp-json/`, and with it the MCP endpoint,
  depends on the rewrite rules.

### The WordPress image

`docker/wordpress/Dockerfile` adds four things to the official image and
changes nothing else:

1. `less`, `unzip`, `curl` and `mariadb-client`, which WP-CLI needs.
2. **WP-CLI 2.12.0** from its GitHub release, verified against the published
   SHA-512.
3. **`wp-cli/ability-command` 1.0.4**, which provides `wp ability`, loaded
   through WP-CLI's `require` config key rather than `wp package install`. The
   package declares `wp-cli/wp-cli ^3.0` (the unreleased WP-CLI 3.0), but its
   code only uses `WP_CLI`, `WP_CLI\Formatter` and `WP_CLI\Utils`, all present
   in 2.12. The tarball has no Composer autoloader;
   `docker/wordpress/ability-command-autoload.php` is a PSR-4 shim in its place.
4. An Apache conf that sets `AllowOverride All` for `/var/www/html` and copies
   the `Authorization` header into the PHP environment, so `.htaccess` rewrites
   and Application Password auth both work.

`/usr/local/bin/wp` drops from root to `www-data` via `runuser`, so WP-CLI never
leaves root-owned files in `wp-content` that Apache cannot write.

### Docker

Two services in `docker-compose.yml`, both published on `127.0.0.1` only:

| Service | Image | Data | Health check |
|---------|-------|------|--------------|
| `db` | `mariadb:11.8.10` (11.8 LTS) | volume `<project>_db_data` | `healthcheck.sh --connect --innodb_initialized`; WordPress waits for it |
| `wordpress` | `docker/wordpress/Dockerfile` on `wordpress:7.2.0-php8.3-apache` | volume `<project>_wp_data` (whole install) | curl `/wp-json/` |

## MCP transport

Claude Code, Cursor, and Codex connect directly to the adapter's default HTTP
server. No proxy or custom MCP server is needed.

The handshake, exercised in full by `tests/integration.sh`:

1. `POST` `initialize` with no session header. The response carries the
   negotiated `protocolVersion`, the server capabilities and an
   `Mcp-Session-Id` header.
2. `POST` `notifications/initialized` with that session header: HTTP 202.
3. Every later `POST` carries `Mcp-Session-Id` and `MCP-Protocol-Version`.
   Without the session header the server returns a JSON-RPC error.
4. `DELETE` with the session header ends the session.

Sessions live in user meta, capped at 32 per user, and expire after a day of
inactivity. `GET` returns 405: the adapter does not implement SSE streaming
yet, which a request/response client does not need.

### Why three tools and not thirty

`tools/list` returns the adapter's three meta-tools, plus one direct tool from MS WP Abilities:

| Tool | Does |
|------|------|
| `mcp-adapter-discover-abilities` | list the abilities this site exposes |
| `mcp-adapter-get-ability-info` | fetch one ability's full schema |
| `mcp-adapter-execute-ability` | run an ability with parameters |
| `execute-ability-with-confirmation` | MS WP Abilities 1.17+: run one of eight hard-to-undo abilities after the user confirms ([approval-gate.md](approval-gate.md)) |

The three-tool design has these trade-offs:

- Sending every ability's full schema on each connection would spend context
  before any work starts and make the model's choice harder.
- The ability set can grow without reconfiguring anything.
- The cost is one extra round trip when the agent needs a schema it has not
  seen.

The abilities are registered with `/` separators
(`mcp-adapter/discover-abilities`); the adapter's `McpNameSanitizer` turns them
into `-` for MCP tool names.

### STDIO

`wp mcp-adapter serve` is a STDIO transport for WP-CLI. It skips HTTP and
authentication, so it tells an adapter fault from a transport fault (command in
[development.md](development.md#speaking-mcp-by-hand)). It is not wired into
Claude Code: that would take a stdio command shelling into Docker, a moving
part that adds no capability.

## Authentication flow

| Step | Check |
|------|-------|
| Agent | sends `Authorization: Basic base64(admin:<application password>)` |
| Apache | `.htaccess` copies `Authorization` into `HTTP_AUTHORIZATION` |
| WordPress REST API | `wp_authenticate_application_password()`, allowed over plain HTTP because `WP_ENVIRONMENT_TYPE` is `'local'` |
| MCP Adapter HttpTransport | `is_user_logged_in()` |
| meta-tool ability | `current_user_can( 'read' )` |
| target ability | its own callback, e.g. `current_user_can( 'edit_posts' )` |

WordPress and the adapter enforce authentication and capabilities.
`WP_ENVIRONMENT_TYPE = 'local'` permits Application Passwords over local HTTP.

## State

| State | Where | Destroyed by |
|-------|-------|--------------|
| Database | volume `<project>_db_data` | `./bin/reset` |
| WordPress core, plugins, themes, uploads | volume `<project>_wp_data` | `./bin/reset` |
| `.env` | repository root, ignored | you, by hand |
| Application Password | `.secrets/application-password`, ignored | `./bin/reset` |
| Claude Code MCP registration | `~/.claude.json` | `./bin/connect --remove` |

`./bin/reset --yes` deletes both volumes and rebuilds from the repository and
`.env`. Export content you need to keep before resetting.

Git tracks infrastructure and documentation only (see
[Project structure](#project-structure)), plus the curated WordPress agent
skills under `.claude/skills/` and their `.agents/skills/` links (GPL-2.0-or-later upstream
copies; see [claude-code.md](claude-code.md)). Excluded:

| Excluded | Why |
|----------|-----|
| `.env` | admin and database passwords |
| `.secrets/` | the Application Password |
| `.mcp.json`, `.claude/settings.local.json` | can hold credentials |
| database dumps, `*.sql` | development state, not source |
| WordPress core, `wp-content/`, uploads | generated; Docker recreates them |
| logs, `vendor/`, `node_modules/`, `tmp/` | build artefacts |

`.gitignore` covers all of it, and CI re-checks that nothing matching a
credential pattern is tracked.

## Design decisions

| Decision | Why |
|----------|-----|
| **No custom MCP server** | The MCP Adapter is the official WordPress bridge from abilities to MCP. A second server would duplicate it and drift from it. |
| **No custom abilities** | MS WP Abilities is the capability layer. A parallel set would fragment what the agent sees and duplicate work maintained upstream. |
| **No proxy** | Claude Code speaks HTTP MCP and the adapter serves it. A proxy would only be justified if the direct path failed; test layers 3 and 4 show it works. |
| **Release ZIPs, not Git checkouts** | MCP Adapter needs Composer dependencies that a tag tarball lacks and the release ZIP carries. Pinning to a tag also means a clone today and a clone next month build the same site. |
| **One volume for the whole install, not a bind mount** | Bind-mounting `wp-content` brings file-ownership and line-ending problems on Windows and macOS, and puts generated files inside the repository. `./bin/wp` and `docker compose cp` reach the volume; [development.md](development.md#working-on-plugin-or-theme-source) shows how to bind-mount a directory for plugin or theme source anyway. |
| **Local scope for the Claude Code registration** | Project scope means a tracked `.mcp.json` with a credential in it, or an env-var indirection set up separately. Local scope is also per project and keeps the credential out of the repository. |

## Project structure

```
wp-agent-harness/
├── .claude/
│   ├── settings.json            approval gate hook (PreToolUse)
│   └── skills/                  curated WordPress agent skills (Claude Code)
├── .codex/config.toml           Codex project MCP (env auth; see docs/codex.md)
├── .cursor/
│   ├── AGENTS.md                Cursor precedence shim
│   ├── hooks.json               approval gate hook (beforeMCPExecution)
│   └── skills/                  same pack for Cursor
├── .github/                     CI, issue and PR templates, Dependabot
│   └── brand/                   README, OG and social images (SVG source + PNG)
├── bin/                         the developer commands
│   ├── lib.sh                   shared helpers, sourced by the rest
│   ├── setup  start  stop  reset
│   ├── status  logs  test  connect  wp
│   ├── seed                     demo content (--remove deletes it)
│   ├── audit                    MS WP Abilities' write audit log
│   └── ability-gate             approval gate run by the agent hooks
├── docker/wordpress/            the WordPress image
│   ├── Dockerfile               base image + WP-CLI + wp ability
│   ├── apache-wordpress.conf    AllowOverride and the Authorization header
│   ├── wp-cli.yml               WP-CLI global config
│   ├── ability-command-autoload.php
│   └── bin/                     scripts that run inside the container
│       ├── wp                   WP-CLI wrapper, drops root to www-data
│       ├── wp-provision         idempotent WordPress provisioning
│       ├── wp-app-password      Application Password lifecycle
│       └── wp-agent-role        publisher login, created on first connect
├── docs/
│   ├── AGENTS.md                canonical agent index
│   ├── agents/                  contract · runtime policy
│   ├── approval-gate · architecture · claude-code · codex · cursor · development
│   └── agent-skills · grok · remote-site · security · troubleshooting
├── examples/                    prompts that work against this site
├── site/                        public marketing landing (not the WP harness)
├── tests/
│   ├── lib.sh                   assertions and a minimal MCP HTTP client
│   ├── repo.sh                  layer 0, no Docker needed
│   ├── smoke.sh                 layers 1-2
│   ├── integration.sh           layer 3
│   ├── agent.sh                 layer 4, selected CLI
│   └── claude-code.sh           compatibility entry point
├── .env.example                 tracked template; .env is ignored
├── AGENTS.md                    root mirror for tools that only read root
├── CLAUDE.md                    Claude Code entry (points at docs/AGENTS.md)
├── llms.txt                     LLM entry: hard rules and file map
├── docker-compose.yml
├── netlify.toml                 301s the old Netlify host; builds skipped (production is Netsons)
└── Makefile
```

Also tracked at the root: `README.md`, `LICENSE`, `NOTICE`, `CHANGELOG.md`.

`site/` is a separate static page, deployed to
[wpagent.marcopontili.com](https://wpagent.marcopontili.com) by
`.github/workflows/deploy.yml` (only `site/` is uploaded; `site/.htaccess`
carries the headers). It does not expose the harness MCP endpoint; the
WordPress install stays on localhost.
