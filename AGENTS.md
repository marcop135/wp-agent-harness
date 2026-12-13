# Agents (Agent Harness for WordPress)

Root entry for coding agents. Full documentation index, commands, and shared
rules: **[docs/AGENTS.md](docs/AGENTS.md)**.

**Maintenance:** When stack pins, commands, or skill triggers change, update this file together with [CLAUDE.md](CLAUDE.md) and [.cursor/AGENTS.md](.cursor/AGENTS.md). See [docs/agents/agent-contract.md](docs/agents/agent-contract.md) (Cross-tool parity).

## What this repo is

Local, disposable WordPress harness for coding agents. Docker Compose runs WordPress and MariaDB on loopback; agents talk to a real site over the official [WordPress MCP Adapter](https://github.com/WordPress/mcp-adapter). This repository does **not** ship an MCP server, abilities framework, or WordPress plugin of its own. The WordPress harness is localhost-only (not a production WordPress deploy); [`site/`](site/) is the public marketing page. Connecting an agent to a separate live site is outside the harness: [remote-site.md](docs/remote-site.md).

## Stack pin

```text
WordPress|7.2.0 (image wordpress:7.2.0-php8.3-apache) | PHP 8.3 | Apache 2.4
MariaDB|11.8.10
MCP Adapter|0.7.3 (GitHub release ZIP)
MS WordPress Abilities|1.17.1 (GitHub release ZIP)
WP-CLI|2.12.0 + ability-command 1.0.4
MCP|meta-tools: discover / get-ability-info / execute-ability; execute-ability-with-confirmation (8 abilities)
Ports|127.0.0.1 only (WP + DB)
```

Common mistakes:

- Inventing ability names or parameters instead of `discover` → `get-ability-info` → `execute`.
- Treating `docker-compose.yml` / `bin/` / `.env` as site content and editing them for a content task.
- Publishing, deleting, or bulk-changing without an explicit ask (default to drafts).
- Putting credentials in a tracked file, or binding ports to `0.0.0.0`.
- Switching the local site to `@wordpress/env`, Playground, or Blueprints.
- Setting `ABILITY_GATE` or editing hook settings: only the user turns the approval gate off (`ABILITY_GATE=off`).
- Routing a write around the approval gate, which asks before every write ability, through `./bin/wp` or `rest-write` ([approval-gate.md](docs/approval-gate.md)).

## Commands (repo root)

| Task | Command |
| --- | --- |
| Provision (idempotent) | `./bin/setup` |
| Register MCP (Claude Code) | `./bin/connect` |
| Print MCP URL + auth export | `./bin/connect --print` (Codex / Grok / Cursor / any client) |
| Connect as a lower-privileged login | `./bin/connect --role publisher` (also with `--print`) |
| Health | `./bin/status` |
| WP-CLI / abilities without MCP | `./bin/wp …` / `./bin/wp ability list` |
| PHP debug log | `./bin/logs --debug` |
| Demo content | `./bin/seed` (`--remove` to delete it) |
| Write abilities agents have called | `./bin/audit` |
| Client-neutral tests (0-3) | `./bin/test` |
| Selected-agent gate (0-4) | `./bin/test --agent codex` (or `claude-code`, `cursor`) |
| Destroy volumes | `./bin/reset` (explicit ask only) |

## Git and PR rules (summary)

- Branch from **`develop`** for day-to-day PRs; release cuts merge into **`main`**. One subject per PR. Template: `.github/PULL_REQUEST_TEMPLATE.md`.
- Never add agent attribution (`Co-authored-by: Cursor`, `@cursoragent`, Made/Generated with Cursor).
- Changelog: behaviour agents rely on → `## [Unreleased]` in `CHANGELOG.md`.

Full detail: [docs/AGENTS.md](docs/AGENTS.md), [docs/agents/agent-contract.md](docs/agents/agent-contract.md).

## Key docs

| Topic | File |
| --- | --- |
| Full index + domain | [docs/AGENTS.md](docs/AGENTS.md) |
| Task contract | [docs/agents/agent-contract.md](docs/agents/agent-contract.md) |
| Risk tiers | [docs/agents/runtime-policy.md](docs/agents/runtime-policy.md) |
| Abilities | [docs/abilities.md](docs/abilities.md) |
| Agent skills map | [docs/agent-skills.md](docs/agent-skills.md), `wp-harness-mcp` for site work |
| Approval gate | [docs/approval-gate.md](docs/approval-gate.md) |
| Architecture | [docs/architecture.md](docs/architecture.md) |
| Claude Code MCP | [docs/claude-code.md](docs/claude-code.md) |
| Codex MCP | [docs/codex.md](docs/codex.md) |
| Grok Build MCP | [docs/grok.md](docs/grok.md) |
| Cursor MCP | [docs/cursor.md](docs/cursor.md) |
| Examples | [examples/README.md](examples/README.md) |
| LLM entry | [llms.txt](llms.txt) |
