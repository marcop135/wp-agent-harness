---
name: wp-harness-mcp
description: "Operates this harness's WordPress site through MCP: discovers abilities, inspects schemas, reads or edits content, uploads media, and verifies changes while preserving write approvals. Use for requests to inspect or change the local WordPress site through the wordpress server. Not for implementing plugins, registering abilities, or changing harness infrastructure."
compatibility: "Requires this repository's Docker Compose harness and a configured WordPress MCP connection. Shell commands use Bash on macOS, Windows Git Bash, and WSL."
license: MIT
---

# WordPress harness MCP

## Establish the target

Read [the repository rules](../../../docs/AGENTS.md) and identify the intended
site before calling a tool. This harness runs a disposable local WordPress
site; a separate live site follows [remote-site.md](../../../docs/remote-site.md).
Never expose the local site or its MCP endpoint beyond loopback.

Check `./bin/status` when the local connection is unavailable. Use the existing
`./bin/setup` and client connection instructions rather than replacing the
stack with wp-env, Playground, or Blueprints. Never run `./bin/reset` without
an explicit request to destroy the volumes. Keep credentials out of tracked
files and output.

Client configuration and skill discovery have one home in the
[tool loading matrix](../../../docs/agents/README.md#tool-loading-matrix).

## Discover, inspect, execute

1. Discover relevant abilities through the configured `wordpress` MCP server's
   `mcp-adapter-discover-abilities` tool.
2. Read the selected ability's input schema with
   `mcp-adapter-get-ability-info`. Do not invent names or parameters.
3. Inspect the existing target and retain its ID before preparing a change.
4. Execute with `mcp-adapter-execute-ability`, using the discovered schema.
   If it returns `confirmation_required`, use
   `execute-ability-with-confirmation` with the inspected parameters.
5. Read back the target and verify the requested result before reporting it.

The [ability reference](../../../docs/abilities.md) explains the available
operations; runtime discovery remains authoritative. For a connection failure,
`./bin/wp ability list` is the independent diagnostic path. Do not route a
write through WP-CLI or `rest-write` to bypass an MCP approval.

## Preserve approvals and content

- Default new content to drafts. Publishing, deleting, and bulk changes need
  an explicit request.
- Preserve unrelated content. Prefer a surgical patch or a staged preview and
  apply workflow; wait for approval of the preview before applying it.
- Preserve the user's [approval gate](../../../docs/approval-gate.md)
  configuration. Only the user changes `ABILITY_GATE`; never change hook
  settings to avoid a prompt.
- For an upload, discover and inspect `request-media-upload` first. Use only
  its returned upload command after approval, then verify the media record.
- Do not edit `docker-compose.yml`, `docker/`, `bin/`, or `.env` for site content.
- For layout, CSS, templates, or images, read the project's design rules and
  check desktop and mobile screenshots before declaring the visual change done.

## Sources

- [Harness rules](../../../docs/AGENTS.md)
- [Approval gate](../../../docs/approval-gate.md)
- [Worked examples](../../../examples/README.md)
