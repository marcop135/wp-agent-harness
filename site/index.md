---
title: "Agent Harness for WordPress: local WordPress for AI agents"
canonical: https://wpagent.marcopontili.com/
description: Run WordPress locally for Claude Code, Codex, and Grok Build over MCP. Free and open source, with logged changes and a reset command.
dateModified: 2026-12-11
---

# Agent Harness for WordPress

**Agent Harness for WordPress** runs a free, open-source WordPress site in Docker on your computer for Claude Code, Codex, and Grok Build. Agents work through the official WordPress [MCP Adapter](https://github.com/WordPress/mcp-adapter) and [Abilities API](https://developer.wordpress.org/apis/abilities-api/).

## What you get

A local WordPress site you can reset. This repo sets up the upstream MCP server and abilities in a reproducible Docker stack.

| Piece | Role |
| --- | --- |
| Docker | WordPress and MariaDB on `127.0.0.1` only; `./bin/reset` rebuilds a clean site, `./bin/setup` can run again without wiping content |
| MCP Adapter | Three meta-tools: discover abilities, inspect a schema, execute |
| 32 abilities | 29 MS WordPress Abilities and 3 core ones, including image uploads and a bridge to any REST route |
| Five test layers | Five layers, from repo checks to a headless Claude Code session. WP-CLI checks each step of that session against the database |
| Agent skills | Curated WordPress skills for blocks, block themes, plugins, REST, the Abilities API, and WP-CLI |
| Approval gate | Claude Code and Grok Build ask before writes; reads run without approval. Write attempts are logged. Codex uses its own approval settings |

## Quick start

Needs Docker Compose v2, Git, Bash, curl, and jq. About ten minutes from clone to first prompt.

```bash
git clone https://github.com/marcop135/wp-agent-harness.git
cd wp-agent-harness
./bin/setup
./bin/connect
```

Codex: [docs/codex.md](https://github.com/marcop135/wp-agent-harness/blob/main/docs/codex.md). Grok Build: [docs/grok.md](https://github.com/marcop135/wp-agent-harness/blob/main/docs/grok.md).

## What to ask your agent

Each example includes the abilities it uses and the expected result.

- [Site inspection](https://github.com/marcop135/wp-agent-harness/blob/main/examples/inspect-site.md) (read-only): "Inspect the local WordPress site. Tell me the WordPress version, active theme, active plugins, site title, available post types, and current content structure."
- [Creating content](https://github.com/marcop135/wp-agent-harness/blob/main/examples/create-content.md) (markdown in, native blocks out): "Create a draft page called "About This Site". Use Gutenberg-compatible content with a heading, two paragraphs, and a list. Do not publish it."
- [Modifying content](https://github.com/marcop135/wp-agent-harness/blob/main/examples/modify-content.md) (the change shown first): "Find the draft page "About This Site" and improve its structure without changing its meaning. Show me the intended changes before applying them."
- [Media](https://github.com/marcop135/wp-agent-harness/blob/main/examples/media.md) (audit first, fix on request): "Inspect the media library and identify images with missing alt text."
- [Plugins and updates](https://github.com/marcop135/wp-agent-harness/blob/main/examples/plugins.md) (read-only): "Inspect the installed plugins and report their active/inactive state and available updates. Do not change anything."
- [Site development](https://github.com/marcop135/wp-agent-harness/blob/main/examples/site-development.md) (inspect, propose, build): "Build a Services section: a top-level "Services" page and three child pages. Keep everything as drafts and show me the structure before you start."

## How a request travels

Describe the change to your agent instead of clicking Save in wp-admin. Follow the four steps below from request to result. Claude Code and Grok Build ask before writes; Codex uses its own approval settings.

1. **Your agent:** describe the change to Claude Code, Codex, or Grok Build. The agent sends an MCP request with a revocable Application Password, acting as the WordPress user who owns it.
2. **Approval gate:** reads run without approval. Claude Code and Grok Build show each write for approval before it runs. Codex uses its own approval settings.
3. **MCP Adapter:** three meta-tools on `127.0.0.1:8080` find the right ability and run it through the Abilities API, with the same permission checks as wp-admin.
4. **WordPress:** WordPress runs Twenty Twenty-Five with MariaDB in disposable Docker volumes. It saves the change, logs it, and returns the result to your agent.

## Docs

- [README](https://github.com/marcop135/wp-agent-harness#readme)
- [Setup and commands](https://github.com/marcop135/wp-agent-harness/blob/main/docs/development.md)
- [Abilities](https://github.com/marcop135/wp-agent-harness/blob/main/docs/abilities.md)
- [Architecture](https://github.com/marcop135/wp-agent-harness/blob/main/docs/architecture.md)
- [Security model](https://github.com/marcop135/wp-agent-harness/blob/main/docs/security.md)
- [Examples](https://github.com/marcop135/wp-agent-harness/tree/main/examples#examples)
- [Troubleshooting](https://github.com/marcop135/wp-agent-harness/blob/main/docs/troubleshooting.md)

## Questions answered

### What is Agent Harness for WordPress?

Agent Harness for WordPress runs a free, open-source WordPress site in Docker on your computer for Claude Code, Codex, and Grok Build. Agents work through the official WordPress MCP Adapter and Abilities API.

### Which AI coding agents work with it?

Claude Code, Codex, and Grok Build. Cursor still works through the same MCP setup.

### How is it different from wp-env or WordPress Playground?

[wp-env](https://developer.wordpress.org/block-editor/reference-guides/packages/packages-env/) and [WordPress Playground](https://wordpress.org/playground/) provide WordPress. This harness also sets up MCP access, abilities, write logging, and approval gates for Claude Code and Grok Build.

### Is the WordPress site public?

No. WordPress binds to `127.0.0.1:8080` and MariaDB to `127.0.0.1:3307`, both on your computer only. This website has no MCP endpoint.

### Where does the site run, and how do I log in?

After `./bin/setup`, open `http://localhost:8080/wp-admin`. Log in as `admin` with `WP_ADMIN_PASSWORD` from `.env`.

### Will the agent publish or delete things on its own?

Claude Code and Grok Build ask before writes and default to drafts. Write attempts are logged. Codex uses its own approval settings. On a machine you trust, `ABILITY_GATE=off` turns the harness prompts off. MS WordPress Abilities still asks before eight hard-to-undo actions in clients that show its form, such as Claude Code.

### How do you reset the local site?

Run `./bin/reset` to delete both Docker volumes and rebuild; `--no-setup` stops after deletion. Running `./bin/setup` alone keeps existing content.

### Can I point an agent at a live site?

Yes. WordPress 6.9+, the MCP Adapter, MS WordPress Abilities, and an Application Password are required. The [live-site guide](https://github.com/marcop135/wp-agent-harness/blob/main/docs/remote-site.md) covers this separate setup, without the harness reset or pinned stack. Calls affect the live site.

### Does this repo ship an MCP server or plugin?

No. Both plugins come from upstream, pinned to tested releases. This repo provides Docker Compose, provisioning, tests, docs, and WordPress agent skills.

## Try it with your agent

Free and open source, with setup in about ten minutes. Everything runs on your computer. Claude Code and Grok Build ask before changes. To start over, `./bin/reset` rebuilds a clean WordPress site. [Get it on GitHub](https://github.com/marcop135/wp-agent-harness).

## License

Development only. The WordPress harness binds to localhost. This website only describes it.

Built and maintained by [Marco Pontili](https://marcopontili.com) · MIT · [marcop135/wp-agent-harness](https://github.com/marcop135/wp-agent-harness) · [Privacy](https://wpagent.marcopontili.com/privacy.html)
