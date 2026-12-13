# Approval gate

The harness hook and the plugin's confirmation form are separate. The hook
passes listed reads and asks about every other ability, including unlisted reads.

| Layer | Runs in | Asks before |
|-------|---------|-------------|
| Harness gate, [`bin/ability-gate`](../bin/ability-gate) | your client, as a hook | every write ability through `mcp-adapter-execute-ability`, and every `execute-ability-with-confirmation` call |
| Plugin confirmation form, MS WP Abilities 1.17+ | WordPress, through MCP elicitation | eight hard-to-undo abilities, in clients that show MCP forms |

## The harness gate

| Client | Wiring |
|--------|--------|
| Claude Code | `PreToolUse` hook in `.claude/settings.json` |
| Grok Build | the same `.claude/settings.json` hook through Grok's Claude compatibility once the project is trusted (`/hooks-trust`), or a user-level hook ([grok.md](grok.md)) |
| Cursor | `beforeMCPExecution` hook in `.cursor/hooks.json`, fail-closed |
| Codex | none; Codex's own approval policy applies |

| Call | Result |
|------|--------|
| `mcp-adapter-execute-ability` with a listed read, including `rest-get` and `preview-post-update` | passes |
| `mcp-adapter-execute-ability` with any ability outside the read list | asks |
| `execute-ability-with-confirmation`, any ability | asks |
| A payload the gate cannot parse | asks |
| `jq` missing | blocks |

`tests/integration.sh` compares the plugin's policy with the gate. The
[ability table](abilities.md#wordpress-core) also lists the WordPress core reads that prompt.

The prompt names the ability and the login each client last connected as.
`./bin/connect` records it in `.secrets/mcp-login` for Claude Code, and
`--print` in `.secrets/mcp-login-print` for Cursor; with no file it names
`WP_ADMIN_USER`. It is a label, not a credential check.

Project hooks run only in a trusted workspace. Check that the client loaded
them (Claude Code: `/hooks`).

## The plugin's confirmation form

MS WP Abilities runs eight abilities only through its own tool,
`execute-ability-with-confirmation`: `apply-post-update`, `trash-post`,
`update-custom-css`, `install-plugin`, `activate-plugin`, `update-plugin`,
`update-theme` and `rest-write`. `mcp-adapter-execute-ability` refuses them
with `confirmation_required`, and the agent calls the confirmation tool instead.

In a client that declares MCP form elicitation, the tool shows a form with the
exact change, built on the server from the real target, and runs the ability
only after you allow it. An approval works once, expires after 10 minutes, and
is bound to the user, site, Application Password, ability and parameters.
Claude Code declares form elicitation
([Claude Code MCP docs](https://code.claude.com/docs/en/mcp#elicitation-modes-claude-code-declares)).
With the harness gate on, Claude Code asks twice for these eight: the hook
prompt, then the form.

A client that does not declare form elicitation runs the eight abilities
without a form. The harness gate still asks in Claude Code, Grok Build and Cursor; in other
clients nothing does. The audit log records each outcome, and `./bin/audit`
prints it:

| `confirmation=` | Meaning |
|-----------------|---------|
| `confirmed` | you allowed it in the form |
| `declined` | you declined; nothing ran |
| `unconfirmed` | the client showed no form; it ran |
| `redirected` | `mcp-adapter-execute-ability` refused it |
| `refused:<reason>` | a check failed; nothing ran |

## Turn the harness gate off

On a machine and site you trust, set `ABILITY_GATE=off` in the environment the
client starts from. The gate then passes every call: the plugin's form still
asks before the eight abilities in clients that show it, and the client's own
permission settings decide the rest. Only the exact value `off` turns it off.

| Where the client starts | Set it with |
|-------------------------|-------------|
| a terminal: macOS (zsh), Windows Git Bash, WSL (bash) | `export ABILITY_GATE=off`, then start the client from that shell |
| Claude Code in an IDE or the desktop app | `"env": { "ABILITY_GATE": "off" }` in `~/.claude/settings.json` |

Turn it back on with `unset ABILITY_GATE` (or remove the `env` entry) and
restart the client. The switch is not read from `.env`, which the agent can
edit. `jq` is still required. `./bin/status` warns while it is set in the
current shell.

With the gate off, a client that shows no form runs the eight abilities
without asking, and the audit log marks them `unconfirmed`: check
`./bin/audit` after a session.

## On a live site

Wire the gate into the client config you use for the live site, pointing at
your clone of this repository. The gate needs `bash` and `jq`. Its read list
follows MS WP Abilities, so an ability from another plugin always asks.

Claude Code, in `~/.claude/settings.json` or the project you run it from:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "__(mcp-adapter-execute-ability|execute-ability-with-confirmation)$",
        "hooks": [
          { "type": "command", "command": "bash /path/to/wp-agent-harness/bin/ability-gate claude", "timeout": 10 }
        ]
      }
    ]
  }
}
```

Cursor, in `~/.cursor/hooks.json`:

```json
{
  "version": 1,
  "hooks": {
    "beforeMCPExecution": [
      { "command": "bash /path/to/wp-agent-harness/bin/ability-gate cursor", "timeout": 10, "failClosed": true }
    ]
  }
}
```

On the server, `wp option get mswpa_write_log --format=json` shows the audit
log, including each `confirmation` outcome.
