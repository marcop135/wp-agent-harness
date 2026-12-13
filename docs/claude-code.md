# Connecting Claude Code

Register the local WordPress MCP endpoint, then verify it from Claude Code.

## Quick start

1. `./bin/setup` (once; creates the admin Application Password).
2. `./bin/connect` registers the `wordpress` MCP server for this project, as
   the administrator. `--role publisher` connects as a lower-privileged login
   instead, created on first use ([agent roles](security.md#agent-roles));
   re-run to switch.
3. `claude` from the repository root. Trust the workspace when asked; that also
   loads the [approval gate](#the-approval-gate).
4. [Verify](#verify-the-connection): `claude mcp get wordpress`, then `/mcp` in
   the session.

Other clients: [Codex](codex.md), [Grok Build](grok.md), [Cursor](cursor.md). How the pieces fit:
[agent-skills.md](agent-skills.md).

## The registration

| | |
|---|---|
| Server name | `wordpress` (`MCP_SERVER_NAME` in `.env`) |
| Transport | `http` |
| URL | `http://localhost:8080/wp-json/mcp/mcp-adapter-default-server` |
| Authentication | `Authorization: Basic <base64 of login:application-password>`, login per `--role` |
| Scope | `local`: this project only, stored in `~/.claude.json` |

`./bin/connect` fills in the URL and credential from `.env` and `.secrets/`:

```bash
claude mcp add --transport http --scope local \
  wordpress \
  http://localhost:8080/wp-json/mcp/mcp-adapter-default-server \
  --header "Authorization: Basic YWRtaW46..."
```

Re-run it after `./bin/reset` to replace the old registration and credential.
`./bin/connect --print` prints the URL and a `WORDPRESS_MCP_BASIC_AUTH` export
for any HTTP MCP client, without needing Claude Code.

## Why `local` scope

| Scope | Applies to | Stored in |
|-------|------------|-----------|
| `local` (used here) | this project, this user | `~/.claude.json`, under the project's path |
| `project` | this project, shared via Git | `.mcp.json` in the repository root |
| `user` | every project | `~/.claude.json`, top level |

The default `local` scope keeps credentials outside Git. For `project` scope,
read the secret from the environment in `.mcp.json`:

```json
{
  "mcpServers": {
    "wordpress": {
      "type": "http",
      "url": "${WORDPRESS_MCP_URL:-http://localhost:8080/wp-json/mcp/mcp-adapter-default-server}",
      "headers": { "Authorization": "${WORDPRESS_MCP_BASIC_AUTH}" }
    }
  }
}
```

`.mcp.json` expands `${VAR}` and `${VAR:-default}` in `url`, `headers`,
`command`, `args` and `env`, but every shell that starts Claude Code then needs
`WORDPRESS_MCP_BASIC_AUTH` exported. `.mcp.json` is in `.gitignore` so an
experiment cannot be committed by accident.

The exported value already includes `Basic `; do not prepend it again.

## Verify the connection

Run from the repository root; a `local`-scope server does not exist anywhere
else.

```bash
claude mcp list
claude mcp get wordpress
```

A working registration shows:

```
wordpress:
  Scope: Local config (private to you in this project)
  Status: ✔ Connected
  Type: http
  URL: http://localhost:8080/wp-json/mcp/mcp-adapter-default-server
  Headers:
    Authorization: Basic ...
```

In a session, `/mcp` lists four tools: the adapter's three meta-tools and MS WP Abilities' confirmation tool ([architecture](architecture.md#why-three-tools-and-not-thirty)).

```
mcp__wordpress__mcp-adapter-discover-abilities
mcp__wordpress__mcp-adapter-get-ability-info
mcp__wordpress__mcp-adapter-execute-ability
mcp__wordpress__execute-ability-with-confirmation
```

Selected-client end-to-end check: `./bin/test agent --agent claude-code`.
The same suite supports Cursor and Codex; only one selected CLI is required.

## The approval gate

- `.claude/settings.json` registers `bin/ability-gate` as a `PreToolUse` hook on
  `mcp-adapter-execute-ability` and `execute-ability-with-confirmation`.
- Reads run without asking; every write ability opens a permission prompt
  naming the ability and the connected login. The eight abilities that need
  confirmation also show the plugin's form.
- Claude Code loads project hooks only once the workspace is trusted; `/hooks`
  lists them.

Details: [approval-gate.md](approval-gate.md).

## Headless use

For a read-only non-interactive request:

```bash
claude -p "Using the WordPress MCP server, list the active plugins." \
  --output-format json \
  --allowedTools "mcp__wordpress" \
  --permission-prompts none
```

- `--allowedTools "mcp__wordpress"` allows the whole server.
- `--permission-prompts none` denies calls that need a permission prompt,
  including writes intercepted by the project hook.
- A headless image upload also needs `Bash(curl:*)` in `--allowedTools`.

The selected-agent test uses a temporary MCP configuration, limits tools to
the adapter, and omits the interactive project hook. Its implementation is
`tests/agent.sh`; run it with `./bin/test agent --agent claude-code`.

## WordPress agent skills

The harness-maintained `wp-harness-mcp` skill (MIT) and a curated subset of
[WordPress/agent-skills](https://github.com/WordPress/agent-skills)
(GPL-2.0-or-later) live in `.claude/skills/`, with per-skill links in `.agents/skills/`, so
Claude Code, Codex, Grok Build, and Cursor share one pack:

| Skill | Role |
|-------|------|
| `wp-harness-mcp` | Harness MCP site workflow, approvals, and verification (maintained here) |
| `wordpress-router` | Classify the task and route to a domain skill |
| `wp-project-triage` | Detect project type, tooling, versions |
| `wp-block-development` | Gutenberg blocks |
| `wp-block-themes` | Block themes, `theme.json`, templates |
| `wp-patterns` | Block patterns |
| `wp-plugin-development` | Plugin architecture, hooks, security |
| `wp-rest-api` | REST routes, schema, auth |
| `wp-wpcli-and-ops` | WP-CLI and ops |
| `wp-abilities-api` | Abilities API registration and consumption |
| `wp-abilities-audit` | Audit REST surface for Abilities registrations |
| `wp-abilities-verify` | Verify Abilities registrations |

The pack uses Docker Compose and MCP, not `wp-env`, `wp-playground`, or
`blueprint`. Site work uses MCP abilities and `./bin/wp`
([CLAUDE.md](../CLAUDE.md)). Agent index:
[AGENTS.md](AGENTS.md).

Refresh from upstream with the `npx skills add` command in
[development.md](development.md#agent-skills-vendored), or clone upstream and
run `skillpack-build.mjs` / `skillpack-install.mjs` with
`--targets=claude,cursor` and the same `--skills=` list. Confirm with
`claude /skills` (or Cursor's skill list) from the repository root.

## Remove the connection

```bash
./bin/connect --remove       # or: claude mcp remove wordpress -s local
```

This only unregisters the server. The Application Passwords stay valid; revoke
them under **Users → Profile → Application Passwords**, or as in
[security.md](security.md#application-passwords).

## When it does not connect

[troubleshooting.md](troubleshooting.md#claude-code) covers server not found,
status not `Connected`, connected but no tools, and every call failing.
