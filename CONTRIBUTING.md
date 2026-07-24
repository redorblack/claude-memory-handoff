# Contributing

Thanks for your interest! A few ground rules keep this plugin safe and honest.

## Before you open a PR

1. **Run the sanitize gate.** This project was distilled from a private workflow. Never commit
   internal identifiers.
   ```bash
   scripts/sanitize-check.sh   # must exit 0
   ```
   Add your org's terms to `scripts/.denylist` (git-ignored) so the gate can catch them locally.

2. **Keep the security contract honest.** The whole trust model is `SECURITY.md`. Any change to
   a hook must preserve it:
   - **Writes stay scoped** to the native memory dir and `/tmp` — never the source tree, never
     outside `$HOME/.claude`.
   - **No network, no telemetry, no execution of input.** Ever.
   - If a change writes a new file or reads a new source, update the table in `SECURITY.md` in
     the same PR. An undocumented write is a bug.

3. **Keep it minimal.** This plugin does exactly one thing: continuity. Do not fold in
   verification gating, behavioral learning, case archiving, or knowledge-base writes — those
   were deliberately removed from `session-end.sh` and must not creep back.

## What good contributions look like

- Better freshness gates or recovery-context selection in `session-start.sh`.
- More robust obs parsing / summary extraction in `session-end.sh`.
- A real `project_wip_handoff.md` writer (see the known gap in the README) — as long as it stays
  scoped and documented in `SECURITY.md`.
- Bilingual docs: keep `README.md` (EN) and `README.zh-CN.md` (ZH) in sync.

## What to avoid

- Any hook that writes outside the memory dir or phones home.
- Re-adding a learning/verification/case engine into the summary writer.
- Silent writes not reflected in `SECURITY.md`.
