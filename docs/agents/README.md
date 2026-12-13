# Agent workflow

Start with the [repository rules](../AGENTS.md). The [agent contract](agent-contract.md)
covers tasks, verification, and Git. The [runtime policy](runtime-policy.md)
explains when to ask for approval.

## Tool loading matrix

Layer 4 tests a CLI against the local site. Grok Build can connect over MCP,
but the test runner accepts only Claude Code, Codex, and Cursor CLI.

| Tool | Entry files | Skills | MCP wiring | Approval gate | Layer 4 test |
| --- | --- | --- | --- | --- | --- |
| Claude Code | `CLAUDE.md` | `.claude/skills/` | `./bin/connect` ([claude-code.md](../claude-code.md)) | `.claude/settings.json` hook | `./bin/test --agent claude-code` |
| Codex | root `AGENTS.md`, `.codex/config.toml` | `.agents/skills/` | `.codex/config.toml` with `WORDPRESS_MCP_BASIC_AUTH` ([codex.md](../codex.md)) | none; Codex's own approval policy | `./bin/test --agent codex` |
| Grok Build | root `AGENTS.md`, `CLAUDE.md` | `.agents/skills/`, `.claude/skills/` | `[mcp_servers.wordpress]` in `~/.grok/config.toml` from `./bin/connect --print` ([grok.md](../grok.md)) | `.claude/settings.json` hook through Claude compatibility | No CLI test |
| Cursor IDE | root `AGENTS.md`, `.cursor/AGENTS.md` | `.claude/skills/`, `.agents/skills/` | HTTP MCP from `./bin/connect --print` in Cursor settings ([cursor.md](../cursor.md)) | `.cursor/hooks.json` hook | Use Cursor CLI |
| Cursor CLI | root `AGENTS.md`, `CLAUDE.md` | `.claude/skills/`, `.agents/skills/` | see [cursor.md](../cursor.md) | see [approval-gate.md](../approval-gate.md) | `./bin/test --agent cursor` |

[Write approvals](../approval-gate.md) · [Bundled skills](../agent-skills.md)
