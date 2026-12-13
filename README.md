<a href="https://wpagent.marcopontili.com">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/brand/readme-dark.png">
    <img src=".github/brand/readme-light.png" alt="Agent Harness for WordPress: local disposable WordPress for coding agents. Your agent, MCP, Abilities, WP.">
  </picture>
</a>

# Agent Harness for WordPress

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![WordPress 7.2.0](https://img.shields.io/badge/WordPress-7.2.0-21759b.svg)](https://wordpress.org/)
[![MariaDB 11.8.10](https://img.shields.io/badge/MariaDB-11.8.10-C3363F.svg)](https://mariadb.org/)
[![Docker Compose v2](https://img.shields.io/badge/Docker_Compose-v2-2496ED.svg)](https://docs.docker.com/compose/)
[![MCP Adapter 0.7.3](https://img.shields.io/badge/MCP_Adapter-0.7.3-555.svg)](https://github.com/WordPress/mcp-adapter)
[![MS Abilities 1.17.1](https://img.shields.io/badge/MS_Abilities-1.17.1-555.svg)](https://github.com/miriamschwab/ms-wp-abilities)

A local disposable WordPress site in Docker for Claude Code, Codex, and Grok Build coding agents. Cursor still works.

- Setup and reset: `./bin/setup` builds it, `./bin/reset` starts fresh.
- The [MCP Adapter](https://github.com/WordPress/mcp-adapter) exposes [WordPress abilities](docs/abilities.md) to your agent.
- By default, the [approval gate](docs/approval-gate.md) asks before writes in trusted Claude Code, Grok Build, and Cursor projects. Codex uses its own approval policy.

Use disposable data. WordPress and MariaDB listen on localhost only.

## What you get

| Feature                                                   | What it does                                         |
| --------------------------------------------------------- | ---------------------------------------------------- |
| [Local WordPress](docs/architecture.md#wordpress)         | WordPress 7.2 and MariaDB in Docker, localhost only  |
| [Abilities](docs/abilities.md)                            | 35 abilities: 29 from MS WP Abilities and 6 from WordPress core |
| [Write approval](docs/security.md#the-approval-gate)      | Which calls prompt for approval in each client           |
| [Audit log](docs/security.md#the-audit-log)               | Recorded write attempts and confirmation outcomes                  |
| [Reset and seed](docs/development.md#commands)            | Clean rebuild, sample content                        |
| [Tests](docs/development.md#testing)                      | Four client-neutral layers and one CLI test        |
| [Agent skills](docs/agent-skills.md) | 12 skills for site work and WordPress development    |

## Quick start

You need Docker Compose v2, Git, Bash, curl, and jq.

```bash
git clone https://github.com/marcop135/wp-agent-harness.git
cd wp-agent-harness
./bin/setup
./bin/status
```

For Claude Code, run `./bin/connect && claude`.

The site runs at `http://localhost:8080`. You log in to wp-admin as `admin`,
with the password stored as `WP_ADMIN_PASSWORD` in `.env`.

To connect as a lower-privileged login instead of the administrator, run
`./bin/connect --role publisher` ([agent roles](docs/security.md#agent-roles)).

Other clients: [Codex](docs/codex.md), [Grok Build](docs/grok.md), and [Cursor](docs/cursor.md).

## What to ask your agent

| Task                                      | Prompt                                            |
| ----------------------------------------- | ------------------------------------------------- |
| [Inspect](examples/inspect-site.md)       | "Inspect the site."                               |
| [Create](examples/create-content.md)      | "Draft a page called About This Site."            |
| [Restructure](examples/modify-content.md) | "Restructure the Wholesale draft. Show me first." |
| [Alt text](examples/media.md)             | "Propose alt text for images missing it."         |
| [Plugins](examples/plugins.md)            | "Report plugins and updates. Change nothing."     |
| [Section](examples/site-development.md)   | "Draft a Services page with three child pages."   |
| [Theme](examples/theme.md)                | "Explain the active theme's templates."           |

## How a request travels

<a href="https://wpagent.marcopontili.com/#how">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/brand/request-flow-dark.gif">
    <img src=".github/brand/request-flow-light.gif" width="865" alt="One prompt from your agent through the approval gate and MCP Adapter to WordPress, and the answer back.">
  </picture>
</a>

```mermaid
flowchart TB
  Agent[Agent] --> Gate{Approval gate}
  Gate -->|read| MCP[MCP Adapter]
  Gate -->|write| You((You))
  You -->|approve| MCP
  MCP --> Abilities[Abilities API]
  Abilities --> WP[WordPress]
  WP --> Log[(Audit log)]
```

## Docs

The [project website](https://wpagent.marcopontili.com) shows sample `./bin/setup` output, an example write-approval prompt, and answers to common questions.

### Getting started

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Development](docs/development.md)                                   | Requirements, commands, configuration, and test layers 0-4                       |
| [Architecture](docs/architecture.md)                                 | Stack, MCP meta-tools, project structure                                    |

### Agents

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Agents](docs/AGENTS.md)                                             | Repository context, commands, and operating rules                                                |
| [Agent contract](docs/agents/agent-contract.md)                      | Task structure, Git workflow, and verification requirements            |
| [Runtime policy](docs/agents/runtime-policy.md)                      | Risk tiers; when to auto-run vs confirm                                     |
| [Client matrix](docs/agents/README.md#tool-loading-matrix)           | Entry files, skills, MCP wiring, gate, and test layer per client            |
| [Claude Code](docs/claude-code.md)                                   | Claude MCP registration, scopes, skills                                     |
| [Codex](docs/codex.md)                                               | Codex MCP setup                                                             |
| [Grok Build](docs/grok.md)                                           | Grok Build MCP setup                                                        |
| [Cursor](docs/cursor.md)                                             | Cursor MCP setup                                                            |
| [Agent skills](docs/agent-skills.md)                                | 12 bundled skills, what each does, and when to use it                       |
| [Approval gate](docs/approval-gate.md)                               | What asks before a write: the harness hook and the plugin's form            |
| [Turn the gate off](docs/approval-gate.md#turn-the-harness-gate-off) | ABILITY_GATE=off for trusted local or live-site use, and what still prompts |

### Site work

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Abilities](docs/abilities.md)                                       | Every ability, what it does, and whether it asks first                      |
| [Examples](examples/README.md)                               | Worked prompts                                                              |
| [Live site](docs/remote-site.md)                                     | Pointing an agent at a remote site, outside the harness                     |

### Security and troubleshooting

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Security](docs/security.md)                                         | Threat model, bindings, credentials                                         |
| [Troubleshooting](docs/troubleshooting.md)                           | Common failure modes                                                        |

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Author

[Marco Pontili](https://marcopontili.com)

## License

The harness is [MIT](LICENSE).<br>
The [agent skills](https://github.com/WordPress/agent-skills), WordPress, and the plugins keep their own licenses, listed in [NOTICE](NOTICE).
