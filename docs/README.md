# Documentation

Guides for running, connecting, securing, and extending the harness.

| Doc                                                             | Covers                                                                      |
| --------------------------------------------------------------- | --------------------------------------------------------------------------- |
| [Development](development.md)                                   | Requirements, commands, versions, URLs, configuration                       |
| [Abilities](abilities.md)                                       | Every ability, what it does, and whether it asks first                      |
| [Approval gate](approval-gate.md)                               | What asks before a write: the harness hook and the plugin's form            |
| [Turn the gate off](approval-gate.md#turn-the-harness-gate-off) | ABILITY_GATE=off for trusted local or live-site use, and what still prompts |
| [Architecture](architecture.md)                                 | Stack, MCP meta-tools, project structure                                    |
| [Claude Code](claude-code.md)                                   | Claude MCP registration, scopes, skills                                     |
| [Codex](codex.md)                                               | Codex MCP setup                                                             |
| [Grok Build](grok.md)                                           | Grok Build MCP setup                                                        |
| [Cursor](cursor.md)                                             | Cursor MCP setup                                                            |
| [AI skills](ai-skills.md)                                       | Agent instructions, MCP, and skills: what lives where                       |
| [Live site](remote-site.md)                                     | Pointing an agent at a remote site, outside the harness                     |
| [Security](security.md)                                         | Threat model, bindings, credentials                                         |
| [Troubleshooting](troubleshooting.md)                           | Common failure modes                                                        |
| [Agents](AGENTS.md)                                             | Agent index and domain rules                                                |
| [Agent contract](agents/agent-contract.md)                      | Task template, git and changelog expectations, cross-tool parity            |
| [Runtime policy](agents/runtime-policy.md)                      | Risk tiers; when to auto-run vs confirm                                     |
| [Client matrix](agents/README.md#tool-loading-matrix)           | Entry files, skills, MCP wiring, gate, and test layer per client            |
| [Examples](../examples/README.md)                               | Worked prompts                                                              |
