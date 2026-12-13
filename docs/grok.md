# Connecting Grok Build

Grok Build uses the local HTTP MCP endpoint. Claude Code is not required.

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
   reads root `AGENTS.md` and `CLAUDE.md`, and the skills under
   `.agents/skills/` and `.claude/skills/`.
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

For endpoint, authentication, and ability failures, use
[Troubleshooting](troubleshooting.md#mcp-adapter).
