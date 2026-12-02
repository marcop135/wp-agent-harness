# What this changes

<!-- One paragraph. What is different after this merges, and why. -->

Closes #

## Type

- [ ] Fix
- [ ] Feature
- [ ] Documentation
- [ ] Version pin
- [ ] CI or tests

## What was run

<!-- Paste the result lines, not the whole output. -->

- [ ] `./bin/test` (client-neutral layers 0-3)
- [ ] `./bin/test agent --agent codex` (layer 4; replace `codex` with the selected CLI)
- [ ] `./bin/reset --yes && ./bin/test` (clean build)
- [ ] `shellcheck bin/* tests/*.sh`

## Checklist

- [ ] `./bin/setup` is still idempotent and still destroys nothing.
- [ ] No credential reaches a tracked file, a log or a build layer.
- [ ] Ports still bind to `127.0.0.1`.
- [ ] A changed version pin is in both `.env` and `.env.example`, with the
      upstream release named in the description.
- [ ] Documentation changed by replacing, not appending: each topic still has
      one home.
