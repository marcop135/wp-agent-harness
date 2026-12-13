# Connecting Cursor

Cursor is still supported. It uses the local HTTP MCP endpoint; Claude Code is
not required.

1. `./bin/setup` (once), then `./bin/connect --print` for the URL and header.
2. In Cursor's MCP settings, add an HTTP server named `wordpress` with that
   `url` and the `Authorization: Basic …` header.
3. Open this repository as the workspace. Cursor reads
   [`.cursor/AGENTS.md`](../.cursor/AGENTS.md) and the skills under
   `.claude/skills/` and `.agents/skills/` (one pack, shared with Claude Code).
4. Verify: ask the agent to discover WordPress abilities; it should see the
   `mcp-adapter-*` tools and `execute-ability-with-confirmation`. Selected-client test: `./bin/test agent --agent cursor`.

**Approval gate.** `.cursor/hooks.json` runs `bin/ability-gate cursor` as a
`beforeMCPExecution` hook before every MCP call, fail-closed. Listed reads pass; every
write ability and every confirmation-tool call asks you first, naming the ability. Project hooks run only in a trusted
workspace. Details: [approval-gate.md](approval-gate.md).

`./bin/connect --print` writes a live Basic auth header to stdout: do not paste
it into tickets or logs ([security.md](security.md#application-passwords)).

For endpoint, authentication, and ability failures, use
[Troubleshooting](troubleshooting.md#mcp-adapter).
