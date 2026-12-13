# Agent workflow (cross-tool)

Shared workflow for Claude Code, Codex, Grok Build, and Cursor. Start with
`docs/AGENTS.md` for repository rules, then use the task contract and risk tiers.

| Doc | Purpose |
| --- | --- |
| [agent-contract.md](agent-contract.md) | Task template, git/changelog expectations, verification, cross-tool parity |
| [runtime-policy.md](runtime-policy.md) | Risk tiers; when to auto-run vs confirm |
| [Agent skills map](../agent-skills.md) | Entry docs vs MCP vs coding skills |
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

One capability table for every client; other pages link here. A cell reading
`see <page>` is documented only on that page.

| Tool | Entry files | Skills | MCP wiring | Approval gate | Layer 4 test |
| --- | --- | --- | --- | --- | --- |
| Claude Code | `CLAUDE.md`, root `AGENTS.md` | `.claude/skills/` | `./bin/connect` ([claude-code.md](../claude-code.md)) | `.claude/settings.json` hook | `./bin/test --agent claude-code` |
| Codex | root `AGENTS.md`, `.codex/config.toml` | `.agents/skills/` | `.codex/config.toml` with `WORDPRESS_MCP_BASIC_AUTH` ([codex.md](../codex.md)) | none; Codex's own approval policy | `./bin/test --agent codex` |
| Grok Build | root `AGENTS.md`, `CLAUDE.md` | `.agents/skills/`, `.claude/skills/` | `[mcp_servers.wordpress]` in `~/.grok/config.toml` from `./bin/connect --print` ([grok.md](../grok.md)) | `.claude/settings.json` hook through Claude compatibility | none yet |
| Cursor IDE | root `AGENTS.md`, `.cursor/AGENTS.md` | `.claude/skills/`, `.agents/skills/` | HTTP MCP from `./bin/connect --print` in Cursor settings ([cursor.md](../cursor.md)) | `.cursor/hooks.json` hook | see [cursor.md](../cursor.md) |
| Cursor CLI | root `AGENTS.md`, `CLAUDE.md` | `.claude/skills/`, `.agents/skills/` | see [cursor.md](../cursor.md) | see [approval-gate.md](../approval-gate.md) | `./bin/test --agent cursor` |

Gate details: [approval-gate.md](../approval-gate.md). Skills and instruction files: [agent-skills.md](../agent-skills.md).
