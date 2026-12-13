# Agent skills

The clone includes 12 skills. Each is a set of instructions an agent can
load for a task. Loading a skill does not change WordPress. The agent makes
changes by calling [MCP abilities](abilities.md) or running commands.

For example, when you ask for a draft page, `wp-harness-mcp` guides the
agent through discovery, schema checks, approval, and verification.
The `create-post` ability creates the draft.

## Included skills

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

The harness maintains [`wp-harness-mcp`](../.claude/skills/wp-harness-mcp/SKILL.md)
under the MIT license. The other 11 come from
[WordPress/agent-skills](https://github.com/WordPress/agent-skills)
under GPL-2.0-or-later. See [how to refresh them](development.md#agent-skills-vendored).

## How clients find skills

Claude Code, Codex, Grok Build, and Cursor share one copy in
[`.claude/skills/`](../.claude/skills/). Each entry in
[`.agents/skills/`](../.agents/skills/) links to that copy.
The [client matrix](agents/README.md#tool-loading-matrix) lists discovery
paths, MCP settings, hooks, and CLI tests.

## Precedence

1. Explicit user instruction for this session.
2. [docs/AGENTS.md](AGENTS.md) / [CLAUDE.md](../CLAUDE.md) / [.cursor/AGENTS.md](../.cursor/AGENTS.md).
3. Coding skills under `.claude/skills/` for WordPress code patterns.
4. Model memory last. Discover abilities at runtime.
