# Documentation

Guides for running, connecting, securing, and extending the harness.

## Getting started

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Development](development.md)                                   | Requirements, commands, configuration, and test layers 0-4                       |
| [Architecture](architecture.md)                                 | Stack, MCP meta-tools, project structure                                    |

## Agents

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Agents](AGENTS.md)                                             | Repository context, commands, and operating rules                                                |
| [Agent contract](agents/agent-contract.md)                      | Task structure, Git workflow, and verification requirements            |
| [Runtime policy](agents/runtime-policy.md)                      | Risk tiers; when to auto-run vs confirm                                     |
| [Client matrix](agents/README.md#tool-loading-matrix)           | Entry files, skills, MCP wiring, gate, and test layer per client            |
| [Claude Code](claude-code.md)                                   | Claude MCP registration, scopes, skills                                     |
| [Codex](codex.md)                                               | Codex MCP setup                                                             |
| [Grok Build](grok.md)                                           | Grok Build MCP setup                                                        |
| [Cursor](cursor.md)                                             | Cursor MCP setup                                                            |
| [Agent skills](agent-skills.md)                                | 12 bundled skills, what each does, and when to use it                       |
| [Approval gate](approval-gate.md)                               | What asks before a write: the harness hook and the plugin's form            |
| [Turn the gate off](approval-gate.md#turn-the-harness-gate-off) | ABILITY_GATE=off for trusted local or live-site use, and what still prompts |

## Site work

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Abilities](abilities.md)                                       | Every ability, what it does, and whether it asks first                      |
| [Examples](../examples/README.md)                               | Worked prompts                                                              |
| [Live site](remote-site.md)                                     | Pointing an agent at a remote site, outside the harness                     |

## Security and troubleshooting

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Security](security.md)                                         | Threat model, bindings, credentials                                         |
| [Troubleshooting](troubleshooting.md)                           | Common failure modes                                                        |
