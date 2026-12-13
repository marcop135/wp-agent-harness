# Connecting Codex

Codex uses the local HTTP MCP endpoint. Claude Code is not required.

## Codex

Codex reads root [AGENTS.md](../AGENTS.md) automatically. The project MCP config
is [`.codex/config.toml`](../.codex/config.toml); it loads only when this
directory is **trusted**.

1. `./bin/setup` (once; creates the Application Password).
2. Export the auth header into the shell that starts Codex:

   ```bash
   eval "$(./bin/connect --print | grep '^export ')"
   ```

   The `export WORDPRESS_MCP_BASIC_AUTH='Basic …'` line is the full `Authorization`
   header value that `.codex/config.toml` reads from the environment. Add
   `--role publisher` to connect as a lower-privileged login, created on first
   use ([agent roles](security.md#agent-roles)).
3. `codex` from the repository root; trust the project when prompted.
4. Verify: `/mcp` in the session, or ask the agent to discover WordPress
   abilities through the `wordpress` server. Without MCP: `./bin/wp ability list`.
   Selected-client test: `./bin/test agent --agent codex`.

| Piece | Where |
|-------|--------|
| MCP URL + header env mapping | `.codex/config.toml` (tracked) |
| Application Password / Basic value | `.secrets/` and your shell env (never committed) |
| Agent guidance | `AGENTS.md`, `docs/AGENTS.md`, `llms.txt` |

- If you change `WP_PORT` in `.env`, update the `url` in `.codex/config.toml` to
  match. `./bin/connect --print` shows the live URL.
- **No approval gate.** Codex has no per-call hook in this repository; writes go
  through Codex's own approval policy
  ([security.md](security.md#the-approval-gate)).

## Grok Build

Moved to [grok.md](grok.md).

## Cursor

Moved to [cursor.md](cursor.md).

## Troubleshooting

For endpoint, authentication, and ability failures, use
[Troubleshooting](troubleshooting.md#mcp-adapter). Agent files and skills are
mapped in [Agent skills](agent-skills.md); Claude Code has its own
[connection guide](claude-code.md).
