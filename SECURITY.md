# Security & Safety Contract

This plugin ships **five opt-in hooks**. Four of them **deliberately write files** — that is the
whole point of continuity — and one (`handoff-nudge`) is a read-only reminder that writes nothing. This document is the explicit contract for
exactly what they read, what they write, and what they will never do.

> **The one difference you must understand before enabling:** this plugin **writes to disk**.
> A read-only orchestrator can promise "no file writes"; a memory system cannot and must not
> hide that it persists state. Everything it writes is **local**, under your own home dir. It
> still makes **no network calls** and sends **nothing** anywhere.

## What each hook does

| Hook (event) | Reads | Writes |
|---|---|---|
| `handoff-nudge.sh` (UserPromptSubmit) | your prompt text on stdin | **nothing** — prints a one-line reminder to stdout when you sound like you're clocking out/in |
| `session-observe.sh` (PostToolUse) | the tool-call payload on stdin | one JSONL line per tool call to `/tmp/claude-obs-<session_id>.jsonl` (500KB cap, auto-archived) |
| `pre-compact.sh` (PreCompact) | `git` status of the current repo | `<memory>/.compact-checkpoint.md`; injects a summary-guidance `systemMessage` |
| `session-start.sh` (SessionStart) | the 3 memory files below (freshness-gated) | nothing new; deletes obs files >120min and session summaries >14d (housekeeping only) |
| `session-end.sh` (Stop) | the obs JSONL for this session | `<memory>/.session-<date>.md` + appends one line to `<memory>/MEMORY.md`; then deletes the obs file |

`<memory>` is always `$HOME/.claude/projects/<project-path-with-slashes-as-dashes>/memory` —
Claude Code's native per-project memory dir. **Nothing is ever written outside `$HOME/.claude`
and `/tmp`.**

## Guarantees

| Guarantee | Detail |
|---|---|
| **No network access** | No hook invokes `curl`/`wget` or any remote endpoint. Your data never leaves the machine. |
| **No telemetry / phone-home** | No analytics, no external logging. The only persistence is the local memory files listed above. |
| **No execution of your input** | Prompt/tool payloads are parsed as JSON and pattern-matched only. They are never `eval`'d or executed as shell. |
| **Scoped writes only** | Writes are confined to the native memory dir and `/tmp`. No hook touches your source tree, git config, or anything under the repo. |
| **Git-gated** | `pre-compact` / `session-start` / `session-end` no-op outside a git repo. |
| **Off by default** | Nothing runs until you copy `hooks/hooks.json.example` to `hooks/hooks.json`. |

## What it does NOT do (scope guarantees)

To stay honest and minimal, `session-end.sh` was **deliberately stripped** of behaviors that a
continuity tool should not silently perform:

- **No verification gating** — it never blocks your `Stop` to force a re-run of tests. (If you
  want a verify gate, that is a separate concern.)
- **No behavioral-pattern learning** — it does not mine your habits into rules.
- **No case/incident detection** — it does not write to any knowledge base.

It records *what happened* (files touched) so the next session can pick up. Nothing more.

## The sanitize gate (`scripts/sanitize-check.sh`)

The hooks were distilled from a private workflow. Run the gate before every publish:

```bash
scripts/sanitize-check.sh   # exit 0 = clean, exit 3 = do NOT publish
```

It scans for leak-prone identifiers (ticket-id shapes, non-example emails, secret-shaped
strings, private IPs). Your org-specific terms go in `scripts/.denylist` (git-ignored; copy
`scripts/denylist.example`).

## Reporting a vulnerability

If you find a way to make a hook execute input, write outside the memory dir, or exfiltrate
data, please open a private security advisory rather than a public issue.

## Data handling summary

This plugin processes **only** your local Claude Code session data, **locally**, and persists a
small set of Markdown files under `$HOME/.claude`. No server component, no external calls.
