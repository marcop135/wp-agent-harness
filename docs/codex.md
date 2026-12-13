# Connecting Codex, Grok Build, and Cursor

All three clients use the local HTTP MCP endpoint. Claude Code is not required.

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

1. `./bin/setup` (once), then `./bin/connect --print` for the URL and header.
2. Add the server to `~/.grok/config.toml`; the user file keeps the header out
   of this repository:

   ```toml
   [mcp_servers.wordpress]
   type = "http"
   url = "http://127.0.0.1:8080/wp-json/mcp/mcp-adapter-default-server"
   headers = { Authorization = "Basic …" }
   ```

3. Run `grok` from the repository root and trust the project when asked. Grok
   reads root `AGENTS.md`, and `CLAUDE.md` through its Claude compatibility.
4. Verify: ask the agent to discover WordPress abilities through the
   `wordpress` server. Without MCP: `./bin/wp ability list`.

**Approval gate.** Grok runs the project's `.claude/settings.json` hook through
its Claude compatibility (`compat.claude.hooks`) once the project is trusted
(`/hooks-trust`). With that compatibility off, add the hook to
`~/.grok/config.toml`:

```toml
[[hooks.PreToolUse]]
matcher = "__(mcp-adapter-execute-ability|execute-ability-with-confirmation)$"
hooks = [{ type = "command", command = "bash /path/to/wp-agent-harness/bin/ability-gate claude", timeout = 10 }]
```

Grok hooks fail open on a timeout or crash; only an explicit ask or deny holds
a call ([Grok hooks](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/10-hooks.md)).
Details: [approval-gate.md](approval-gate.md).

## Cursor

1. `./bin/setup` (once), then `./bin/connect --print` for the URL and header.
2. In Cursor's MCP settings, add an HTTP server named `wordpress` with that
   `url` and the `Authorization: Basic …` header.
3. Open this repository as the workspace. Cursor reads
   [`.cursor/AGENTS.md`](../.cursor/AGENTS.md) and the skills under
   `.claude/skills/` and `.agents/skills/` (one pack, shared with Claude Code).
4. Verify: ask the agent to discover WordPress abilities; it should see the
   the `mcp-adapter-*` tools and `execute-ability-with-confirmation`. Selected-client test: `./bin/test agent --agent cursor`.

**Approval gate.** `.cursor/hooks.json` runs `bin/ability-gate cursor` as a
`beforeMCPExecution` hook before every MCP call, fail-closed. Reads pass; every
write ability and every confirmation-tool call asks you first, naming the ability. Project hooks run only in a
trusted workspace. Details: [approval-gate.md](approval-gate.md).

`./bin/connect --print` writes a live Basic auth header to stdout: do not paste
it into tickets or logs ([security.md](security.md#application-passwords)).

## Troubleshooting

For endpoint, authentication, and ability failures, use
[Troubleshooting](troubleshooting.md#mcp-adapter). Agent files and skills are
mapped in [AI skills](ai-skills.md); Claude Code has its own
[connection guide](claude-code.md).
