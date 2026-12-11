# Security model

Use the harness only for local development with disposable data.

## At a glance

- The agent connects as a WordPress **administrator** unless you pick another
  [role](#agent-roles). That includes installing plugins and writing to any REST
  route, so treat the MCP endpoint like the admin password.
- In Claude Code and Cursor, [every write asks you first](#the-approval-gate).
  Codex has no such hook here.
- The shell is outside all of this. `./bin/wp` and `curl` go through the
  client's own command approval. The gate approves issuing an upload link; that
  approval covers the `curl` that sends the file.
- The site and database [listen on localhost only](#localhost-binding).

## How the controls fit together

Controls apply at each step of the request path:

| Hop | Control | Enforced by |
|-----|---------|-------------|
| [Your Agent](#your-agent) | [Approval gate](#the-approval-gate): reads pass, writes ask | `bin/ability-gate`, Claude Code and Cursor only |
| [MCP Adapter](#mcp-adapter) | [Application Password](#application-passwords) login; [loopback-only](#localhost-binding) ports | WordPress core; Compose, `./bin/setup`, `./bin/status` |
| [Abilities API](#abilities-api) | [Capability checks and the hard-block list](#capability-checks-and-the-hard-block-list); [agent roles](#agent-roles) | WordPress, MS WP Abilities |
| [WordPress](#wordpress) | [Audit log](#the-audit-log); disposable state | MS WP Abilities; `./bin/reset` |

## What the agent can do

As administrator, the agent can:

- create, edit, publish and trash any post or page
- create categories and tags; update media metadata; upload images
- read the user list and site settings
- **install and activate plugins from wordpress.org**, which is arbitrary code
  execution in the WordPress container
- **update plugins and themes**
- **call `rest-write`**: POST, PUT, PATCH or DELETE on any registered REST route,
  including routes other plugins add

## Your Agent

### The approval gate

MS WP Abilities requests confirmation but cannot verify that a human gave it.
Its two-step content update (`preview-post-update`, then `apply-post-update`)
and instruction to announce `rest-write` do not prevent an agent from writing,
including after prompt injection through content or a tool response.

`bin/ability-gate` checks each `mcp-adapter-execute-ability` call in the client:

| Client | Wiring | Write call |
|--------|--------|------------|
| Claude Code | `PreToolUse` hook in `.claude/settings.json` | asks you, naming the action and the WordPress user it runs as |
| Cursor | `beforeMCPExecution` hook in `.cursor/hooks.json`, fail-closed | asks you, naming the action and the WordPress user it runs as |
| Codex | none | Codex's own approval policy applies |

| Call | Result |
|------|--------|
| A listed read, including `rest-get` and `preview-post-update` | passes |
| Any write ability, any ability from another plugin, any call the gate cannot parse | asks |

The read list mirrors the pinned plugin's policy table, and
`tests/integration.sh` fails if the two disagree.

The prompt names the login each client last connected as. `./bin/connect`
records it in `.secrets/mcp-login` for Claude Code, and `--print` in
`.secrets/mcp-login-print` for Cursor; with no file it names `WP_ADMIN_USER`.
It is a label, not a credential check.

Project hooks run only in a trusted workspace. Check that the client loaded
them (Claude Code: `/hooks`).

## MCP Adapter

### Application Passwords

MCP requests log in with a WordPress **Application Password**, not the admin
password.

| | |
|---|---|
| Issued by | WordPress; shown once, revocable on its own |
| Count | one per [role](#agent-roles), on that role's user, labelled `claude-code-mcp` |
| Stored in | `.secrets/application-password` (admin) and `.secrets/application-password-publisher`, both git-ignored; Claude Code's `~/.claude.json`, outside this repository |
| File modes | `.env` and each password file `0600` inside a `0700` `.secrets/`, where the filesystem enforces Unix modes |

Revoke them:

```bash
docker compose exec -T wordpress wp-app-password delete            # admin
docker compose exec -T wordpress wp-app-password delete agent-publisher
rm -rf .secrets
./bin/connect --remove
unset WORDPRESS_MCP_BASIC_AUTH   # if you exported it from --print
```

Where the header is exposed:

- `./bin/connect --print` writes the live Basic auth header to stdout (Codex and
  Cursor need it). Keep it out of tickets and logs; clear it from shell history
  on shared machines.
- `claude mcp add --header` puts the header on the process argv briefly. Do not
  run `./bin/connect` on a multi-user host you do not trust.

#### Why plain HTTP works, and why that matters

WordPress refuses Application Passwords over plain HTTP unless the site is a
local environment, so `wp-config.php` sets `WP_ENVIRONMENT_TYPE = 'local'`.
**That is the only reason this works over `http://`, and the reason the site
must never be reachable from anywhere else.**

Unauthenticated MCP requests return HTTP 401. `tests/integration.sh` checks
both missing and incorrect credentials.

### Localhost binding

Both published ports bind to loopback, not `0.0.0.0`:

```yaml
ports:
  - "127.0.0.1:${WP_PORT:-8080}:80"      # wordpress
  - "127.0.0.1:${DB_PORT:-3307}:3306"    # db
```

Nothing on your network or the internet reaches either service.
`tests/smoke.sh` asserts the binding, so a change that widens it fails CI.
`./bin/setup` and `./bin/status` refuse any Compose publish whose `host_ip` is
not `127.0.0.1`, and refuse `network_mode: host`, overrides included.

Never:

- change the bindings to `0.0.0.0` or drop the host part
- publish the same ports from a `docker-compose.override.yml`
- set `network_mode: host` (Compose then ignores `ports` and binds all
  interfaces)
- tunnel the port (ngrok, Cloudflare Tunnel, `ssh -R`)
- run this on a shared or public host, or behind a reverse proxy

A separate live site is covered in [remote-site.md](remote-site.md). It is
outside the harness, and none of these guarantees apply.

## Abilities API

### Capability checks and the hard-block list

Every ability runs its own WordPress permission callback against the connected
user. On top of that, MS WP Abilities hard-blocks four things in
`mswpa_rest_write_blocked_reason()`, whatever the agent asks:

- writes to `/wp/v2/users`
- `DELETE` on `/wp/v2/plugins`
- writes to `/wp/v2/settings`
- any `force=true` permanent delete

Other routes still depend on capability checks and client approval. Verify
the block list in the pinned plugin source.

### Agent roles

Because every ability checks the connected user, a lower-privileged login narrows
what the agent can do in every client. Connect as one:

```bash
./bin/connect --role publisher            # Claude Code
./bin/connect --print --role publisher    # Codex, Cursor
```

The first connect creates the login and its Application Password.
`./bin/setup` creates neither, and plain `./bin/connect` stays admin.

| | `admin` | `publisher` |
|---|---------|-------------|
| Login (`.env`) | `WP_ADMIN_USER` | `WP_PUBLISHER_USER` |
| WordPress role | administrator | `agent_publisher`: editor minus every `delete_*` capability |
| Can | everything in [What the agent can do](#what-the-agent-can-do) | create, edit and publish posts and pages; terms; media metadata; image uploads |
| Refused | the [hard-block list](#capability-checks-and-the-hard-block-list) only | trash and delete by any route, plugins, themes, menus, site settings, users |

Use `admin` for code, settings and plugins, and `agent-publisher` for content
and uploads.

Default author: Tools > WP Abilities sets the `mswpa_default_author` option
(`{from,to}`). It is off by default and applies to new items only, for one
pair. An explicit `create-post` `author` wins.

Limits of the publisher:

- It can publish any content, including unfiltered HTML (the editor's
  `unfiltered_html`), and it keeps term management.
- There is no read-only role. MS WP Abilities checks `edit_posts` for its read
  abilities, the same capability `create-post` checks, so a role that can read
  through MCP can also create posts.

`wp-agent-role` re-syncs the publisher's capabilities on every
`./bin/connect --role publisher`, and `tests/integration.sh` checks them over
WP-CLI, MCP and REST.

For a stricter bar on every login, raise the meta-tools' capability with a
must-use plugin:

```php
add_filter( 'mcp_adapter_execute_ability_capability', fn() => 'edit_posts' );
```

## WordPress

### The audit log

MS WP Abilities records every write-ability call in the `mswpa_write_log`
option at the start of execution, so calls refused by a permission check or the
hard-block list are recorded too. Each entry holds the ability, the user, the
time and identifiers such as `post_id` or `slug`. A successful upload adds a
`rest:ms-wp-abilities/v1/upload` entry with the media `ID`; failed uploads are
not logged. Content is never stored. The
log keeps the last 100 entries; `./bin/audit` prints it.

The database and WordPress install live in Docker volumes, and `./bin/reset`
destroys and rebuilds them.

## The repository

### Secrets and downloads

**Credentials stay out of Git.** `.gitignore` excludes `.env`, `.secrets/`,
`.mcp.json`, `.claude/settings.local.json`, `*.sql`, `*.pem`, `*.key` and the
generated WordPress state. The tracked `.env.example` holds `CHANGE_ME`
placeholders, and `./bin/setup` replaces each with a random 32-character secret,
in `.env` only. A committed credential has to be rotated, whatever the
repository's visibility. CI fails if a tracked file matches a credential
pattern, or if `.env`, `.secrets/` or a `.sql` dump shows up in `git ls-files`.

**Downloads are checksummed.** Digests sit next to the version pins in
`.env.example`.

| Download | Checked | Where |
|----------|---------|-------|
| MCP Adapter and MS WP Abilities release ZIPs | SHA-256 | `wp-provision`, before install |
| `wp-cli/ability-command` tarball | SHA-256 | Docker image build |
| WP-CLI phar | SHA-512 | Docker image build |

### Authentication guarantees

- disable WordPress authentication, nonces or capability checks
- add an unauthenticated endpoint
- widen the MCP Adapter's default permission callbacks
- mark extra abilities public (the public set is whatever MS WP Abilities and
  the adapter ship)
- install a plugin whose job is to bypass something

Integration changes must preserve these controls.

## Reporting

Issues in the MCP Adapter or MS WP Abilities belong upstream:

- https://github.com/WordPress/mcp-adapter/security
- MS WP Abilities: tracker linked in [NOTICE](../NOTICE)
