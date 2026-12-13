# Agents: Agent Harness for WordPress

Documentation index, commands, and shared rules for agents working in this repository.

Root [`AGENTS.md`](../AGENTS.md) mirrors the key rules for tools that load only the repository root (see [Vercel: AGENTS.md vs skills](https://vercel.com/blog/agents-md-outperforms-skills-in-our-agent-evals)).

**Which file each agent loads:**

- [Claude Code](https://code.claude.com/docs): [`CLAUDE.md`](../CLAUDE.md) at session start.
- [Grok Build](https://docs.grok.com/build): root [`AGENTS.md`](../AGENTS.md), and [`CLAUDE.md`](../CLAUDE.md) through its Claude compatibility.
- [Cursor agent](https://docs.cursor.com/agent): root [`AGENTS.md`](../AGENTS.md) and [`.cursor/AGENTS.md`](../.cursor/AGENTS.md) (precedence there).
- [Cursor CLI](https://cursor.com/docs/cli/using): root [`AGENTS.md`](../AGENTS.md) and [`CLAUDE.md`](../CLAUDE.md); not `.cursor/AGENTS.md`.
- Project skills: [`.claude/skills/`](../.claude/skills/), linked per skill from [`.agents/skills/`](../.agents/skills/).

**Update this file** when changing shared narrative, then refresh the root mirror, `CLAUDE.md`, and `.cursor/AGENTS.md` (see [agents/agent-contract.md](agents/agent-contract.md), Cross-tool parity).

Portable task contract: [agents/agent-contract.md](agents/agent-contract.md).

Read the repository and discover runtime schemas before using abilities, MCP tools, Docker, or `./bin/*`. Never invent ability names or parameters from memory.

**What this repo is:** a local, disposable WordPress harness for coding agents. It does **not** ship an MCP server, an abilities framework, or a WordPress plugin of its own. Those live upstream. What lives here is Docker Compose, provisioning, Application Password auth for the MCP endpoint, five test layers (0–4), docs, examples, and a curated set of WordPress agent skills. The WordPress harness is localhost-only (not a production WordPress deploy); [`site/`](../site/) is the public marketing page.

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

---

## [Agent Harness for WordPress Docs Index]

Paths are repo-relative from project root unless noted.

|root:{README.md,CHANGELOG.md,AGENTS.md,CLAUDE.md,llms.txt,CONTRIBUTING.md,SECURITY.md,CODE_OF_CONDUCT.md,LICENSE,NOTICE,Makefile,docker-compose.yml,.env.example,netlify.toml,site/}
|docs:{README.md,AGENTS.md,abilities.md,approval-gate.md,agent-skills.md,architecture.md,claude-code.md,codex.md,cursor.md,development.md,grok.md,remote-site.md,security.md,troubleshooting.md}
|docs/agents:{README.md,agent-contract.md,runtime-policy.md}
|examples:{README.md,inspect-site.md,create-content.md,modify-content.md,media.md,theme.md,plugins.md,site-development.md}
|bin:{setup,start,stop,status,reset,connect,wp,logs,test,ability-gate,audit,seed,lib.sh}
|tests:{repo.sh,smoke.sh,integration.sh,agent.sh,claude-code.sh,lib.sh}
|docker/wordpress:{Dockerfile,wp-cli.yml,apache-wordpress.conf,ability-command-autoload.php,bin/wp,bin/wp-provision,bin/wp-app-password,bin/wp-agent-role}
|.claude:{settings.json (approval gate hook),skills/}
|.claude/skills:{wordpress-router,wp-harness-mcp,wp-abilities-api,wp-abilities-audit,wp-abilities-verify,wp-block-development,wp-block-themes,wp-patterns,wp-plugin-development,wp-project-triage,wp-rest-api,wp-wpcli-and-ops}
|.cursor:{AGENTS.md,hooks.json (approval gate hook),skills/ (mirror of .claude/skills)}
|.codex:{config.toml}
|.github:{workflows/test.yml,workflows/links.yml,workflows/deploy.yml,dependabot.yml,CODEOWNERS,PULL_REQUEST_TEMPLATE.md,ISSUE_TEMPLATE/*}

---

## Commands

| Task | Command |
| --- | --- |
| First-time / idempotent provision | `./bin/setup` |
| Register MCP with Claude Code | `./bin/connect` |
| Print MCP URL + auth export (Codex / Grok / Cursor) | `./bin/connect --print` |
| Connect as a lower-privileged login ([roles](security.md#agent-roles)) | `./bin/connect --role publisher` |
| Container / WP / ability / MCP health | `./bin/status` |
| WP-CLI inside the container | `./bin/wp <args>` |
| List abilities without MCP | `./bin/wp ability list` |
| PHP debug log | `./bin/logs --debug` |
| Demo content (add / remove) | `./bin/seed` / `./bin/seed --remove` |
| Write abilities agents have called | `./bin/audit` |
| Client-neutral tests (0-3) | `./bin/test` |
| Selected-agent gate (0-4, costs model turns) | `./bin/test --agent codex` (or `claude-code`, `cursor`) |
| Destroy and rebuild volumes | `./bin/reset` (needs explicit ask) |

`./bin/wp ability list` and `./bin/wp ability run` are the independent diagnostic path: if an ability works there but not over MCP, the problem is in the MCP layer, not in WordPress.

---

## Condensed domain knowledge (read full files when editing)

**MCP loop:** The adapter's default server exposes three meta-tools, not one tool per capability: `mcp-adapter-discover-abilities`, `mcp-adapter-get-ability-info`, `mcp-adapter-execute-ability`. MS WP Abilities adds `execute-ability-with-confirmation` for eight hard-to-undo abilities, which `execute-ability` refuses with `confirmation_required`. Discover, inspect the schema, execute. Call `get-ability-info` when unsure. Abilities come from MS WP Abilities and WordPress core (`core/*`). Its `rest-get` and `rest-write` abilities bridge to any registered REST route.

**Site work:** Inspect before change. Prefer WordPress-native APIs and conventions. Write Gutenberg-compatible block markup; `create-post` accepts markdown and converts server-side. Default to drafts. Do not publish, delete, or bulk-change unless asked. Content edits: `patch-post-content` (surgical) or `preview-post-update` then `apply-post-update` (staged; state the change and wait for a real answer before applying). The approval gate (`bin/ability-gate`, wired in `.claude/settings.json` and `.cursor/hooks.json`) makes the client ask before every write ability; do not route a write around it through `./bin/wp` or `rest-write`. Only the user turns the gate off (`ABILITY_GATE=off`); never set it or edit hook settings yourself. An upload goes through `request-media-upload` first; send the file only with the returned command, after approval. Destructive ops (trash, deactivate plugins, change site settings) need an explicit instruction first.

**Infrastructure vs site:** `docker-compose.yml`, `docker/`, `bin/`, and `.env` are the environment, not the site. Do not change them for a content or site-building task; say so first if a task needs an infra change. Volumes are disposable: `./bin/reset` destroys and rebuilds them. Never store non-reproducible data there.

**Skills:** `wp-harness-mcp` covers site work through MCP, including discovery, schema inspection, write approvals, and verification. Curated [WordPress/agent-skills](https://github.com/WordPress/agent-skills) under `.claude/skills/` cover coding (blocks, themes, plugins, REST, Abilities API, WP-CLI, router/triage). Site work uses the `wordpress` MCP abilities or `./bin/wp`. Do not switch to `@wordpress/env`, WordPress Playground, or Blueprints for the local site.

**Boundaries:** Never expose this harness's MCP endpoint or WordPress site beyond localhost. A separate live site is outside the harness: [remote-site.md](remote-site.md). Never put credentials in a tracked file (`.env` and `.secrets/` stay ignored). Test content must be uniquely named and cleaned up. `./bin/reset` is the only thing allowed to destroy unrelated development content.

**Git:** Branch from `develop`; releases merge to `main`. Conventional subjects. PRs use `.github/PULL_REQUEST_TEMPLATE.md`. Never add agent attribution (`Co-authored-by: Cursor`, `@cursoragent`, Made/Generated with Cursor). Detail: [CONTRIBUTING.md](../CONTRIBUTING.md), [agents/agent-contract.md](agents/agent-contract.md).

**Upstream bugs:** Ability, MCP protocol, or adapter bugs belong upstream ([WordPress/mcp-adapter](https://github.com/WordPress/mcp-adapter/issues), [MS WP Abilities](https://github.com/miriamschwab/ms-wp-abilities/issues)), not here. Use `./bin/wp ability run <name> --user=admin` to tell the layers apart.
