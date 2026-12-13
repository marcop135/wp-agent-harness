# Agent skills in this harness

Agent instructions, site access, coding skills, and client configuration have
separate roles:

| Path | For | Role |
| --- | --- | --- |
| `llms.txt`, `AGENTS.md`, `docs/AGENTS.md`, `CLAUDE.md`, `.cursor/AGENTS.md` | Any coding agent (Claude Code, Codex, Grok Build, Cursor, …) | How to work in this repository: MCP loop, drafts by default, infra vs site, commands |
| `wordpress` MCP / `./bin/wp` | Site work | Drive the local WordPress install (discover → schema → execute, or WP-CLI abilities) |
| `.claude/skills/` (linked from `.agents/skills/`) | Site workflow and WordPress coding | `wp-harness-mcp` for this harness; curated [WordPress/agent-skills](https://github.com/WordPress/agent-skills) for code patterns |
| `.codex/config.toml` | OpenAI Codex | Project MCP URL + `WORDPRESS_MCP_BASIC_AUTH` header ([codex.md](codex.md)) |

Skills come with the clone. Use `wp-harness-mcp` for site work through MCP;
use the coding skills for code patterns. Agent rules start at
[docs/AGENTS.md](AGENTS.md); task structure and risk tiers are in [agents/](agents/).

## Per client

Entry files, skills, MCP wiring, approval gate, and test layer for each client are in
the [tool loading matrix](agents/README.md#tool-loading-matrix).

## Site workflow and coding skills

[`wp-harness-mcp`](../.claude/skills/wp-harness-mcp/SKILL.md) covers runtime
discovery, schema inspection, write approvals, uploads, and read-back verification.

The [skill reference](claude-code.md#wordpress-agent-skills) lists the curated
pack and upstream refresh procedure. It uses this harness's Docker Compose
stack, not `wp-env`, Playground, or Blueprints.

Skills live once in `.claude/skills/`; `.agents/skills/<name>` links serve Codex and Cursor.
After a refresh, check discovery with `claude /skills`, Codex `/skills`, or Cursor's skill
list from the repository root.

## Precedence

1. Explicit user instruction for this session.
2. [docs/AGENTS.md](AGENTS.md) / [CLAUDE.md](../CLAUDE.md) / [.cursor/AGENTS.md](../.cursor/AGENTS.md).
3. Coding skills under `.claude/skills/` for WordPress code patterns.
4. Model memory last. Discover abilities at runtime.
