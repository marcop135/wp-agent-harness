# Agent workflow (cross-tool)

Shared workflow for Claude Code, Codex, Grok Build, and Cursor. Start with
`docs/AGENTS.md` for repository rules, then use the task contract and risk tiers.

| Doc | Purpose |
| --- | --- |
| [agent-contract.md](agent-contract.md) | Task template, git/changelog expectations, verification, cross-tool parity |
| [runtime-policy.md](runtime-policy.md) | Risk tiers; when to auto-run vs confirm |
| [AI skills map](../ai-skills.md) | Entry docs vs MCP vs coding skills |
| [Codex](../codex.md) | Codex trust + `.codex/config.toml` + env auth |
| [Grok Build](../grok.md) | Grok Build MCP setup |
| [Cursor](../cursor.md) | Cursor MCP setup |
| [../AGENTS.md](../AGENTS.md) | Full docs index, commands, condensed domain rules |

Root [`AGENTS.md`](../../AGENTS.md) mirrors the shared rules. Client entries are
[`CLAUDE.md`](../../CLAUDE.md), [`.cursor/AGENTS.md`](../../.cursor/AGENTS.md),
and [`.codex/config.toml`](../../.codex/config.toml). All clients share the
WordPress skills in [`.claude/skills/`](../../.claude/skills/), linked from
[`.agents/skills/`](../../.agents/skills/).

## Tool loading matrix

| Tool | Entry files | Skills / MCP |
| --- | --- | --- |
| Claude Code | `CLAUDE.md`, root `AGENTS.md` | `.claude/skills/`; `./bin/connect` |
| Cursor IDE | root `AGENTS.md`, `.cursor/AGENTS.md` | `.claude/skills/`, `.agents/skills/`; MCP from `--print` |
| Cursor CLI | root `AGENTS.md`, `CLAUDE.md` | `.claude/skills/`, `.agents/skills/` |
| Codex | root `AGENTS.md`, `.codex/config.toml` | `.agents/skills/`; MCP via `WORDPRESS_MCP_BASIC_AUTH` |
| Grok Build | root `AGENTS.md`, `CLAUDE.md` | `.agents/skills/`, `.claude/skills/`; MCP via `[mcp_servers.wordpress]` in `~/.grok/config.toml` from `--print` |
