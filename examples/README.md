# Examples

Each example provides a prompt, the abilities it uses, the expected result,
and a WP-CLI check. Start the harness and load demo content:

```bash
./bin/start
./bin/seed                    # demo content the examples use (./bin/seed --remove deletes it)
./bin/connect                 # Claude Code
# or: eval "$(./bin/connect --print | grep '^export ')"   # Codex
claude                        # or: codex
./bin/audit                   # the writes agents made
```

For Cursor, add the printed URL and header in
[MCP settings](../docs/cursor.md).

| Example | Covers | Writes |
|---------|--------|--------|
| [inspect-site.md](inspect-site.md) | Version, theme, plugins, post types, content | None |
| [create-content.md](create-content.md) | A draft page in native blocks | Draft, gate asks |
| [modify-content.md](modify-content.md) | Restructuring the seeded Wholesale draft, diff first | Gate asks |
| [theme.md](theme.md) | Twenty Twenty-Five's templates, parts and patterns | None |
| [media.md](media.md) | Seeded images missing alt text, and fixing them | Gate asks |
| [plugins.md](plugins.md) | Installed plugins, state, available updates | None |
| [site-development.md](site-development.md) | A Services section on the existing architecture | Drafts, gate asks |

Reads (`get-*`, `rest-get`, `preview-post-update`, `core/get-*`) run freely.
Every other ability changes the site; in Claude Code, Grok Build, and Cursor the
approval gate asks before each call, naming the ability
([docs/security.md](../docs/security.md#the-approval-gate)).

Each prompt takes several tool calls: a discovery or schema lookup, then the
work ([docs/architecture.md](../docs/architecture.md#why-three-tools-and-not-thirty)).
The pinned MS WP Abilities release defines the real set:

```bash
./bin/wp ability list --fields=name,label
```

## End-to-end demonstration

[create-content.md](create-content.md) includes a create, read, edit, and trash
walkthrough. The automated test uses one selected CLI, verifies each step with
WP-CLI, and removes its uniquely named test page:

```bash
./bin/test agent --agent codex
```

Select `codex`, `claude-code`, or `cursor`; one successful client is required.
