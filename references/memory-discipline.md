# Memory & Handoff Discipline

> Reference rule shipped with claude-memory-handoff. Generic, no project-specific content.
> The hooks handle checkpoints and session summaries automatically; this rule covers the parts
> that need *your* judgment — what's worth writing to memory, and how to hand off mid-task.

## When to write a memory (proactive triggers)

Don't wait until you stop. Write a memory file the moment one of these happens:

| Trigger | What to write |
|---|---|
| **Key decision** — an architecture/tech choice with rationale | `decision_<topic>.md` — the choice + why + alternatives rejected |
| **Non-obvious discovery** — a debug root cause, a surprising behavior | `discovery_<topic>.md` — the symptom, the root cause, how to spot it next time |
| **Milestone** — a phase done, a feature shipped | update the handoff / session note |
| **Correction received** — the user told you to work differently | `feedback_<topic>.md` — the rule + why + how to apply |

## Memory file format

One fact per file, under your project's native memory dir:

```markdown
---
name: <short-kebab-case-slug>
description: <one-line summary — used to judge relevance on recall>
metadata:
  type: project | decision | discovery | feedback
---

<the fact. For feedback, follow with **Why:** and **How to apply:** lines.
 Link related memories with [[their-slug]].>
```

Then add a one-line pointer to `MEMORY.md` (the index the session loads):
`- [Title](file.md) — hook`. Never put memory content in `MEMORY.md` itself.

## The handoff (`project_wip_handoff.md`)

When you stop **mid-task** (end of day, context switch), write a handoff so the next session's
`SessionStart` can resurface it as `focus:`. This is the one file the hooks read but never write —
it's a human judgment call.

**Clock-out trigger — write it:** 收工 / 下班 / 明天继续 · "stopping for now" / "wrap up" /
"pick this up tomorrow". Write the handoff *before* you leave.

**Clock-in trigger — read it:** 继续 / 开工 / 接着做 · "resume" / "back to work" / "where I left
off". Recover context *before* acting: read `project_wip_handoff.md`, skim the latest
`.session-*.md`, then restate the goal in one sentence.

The optional `handoff-nudge` hook (`hooks/handoff-nudge.sh`) watches for these phrases and prints a
one-line reminder — it **never writes the file itself**; the content stays your judgment call.

**Template:**

```markdown
---
name: wip-handoff
description: WIP handoff — <one-line task>
metadata:
  type: project
---

## Task
<what you're in the middle of>

## Progress
<what's done, what works>

## Uncommitted
<files changed but not committed; anything half-done>

## Next steps
<the very next action, concretely>

## Notes / gotchas
<traps the next session should know>
```

**Delete it when the task is done** — a stale handoff misleads. The `SessionStart` hook already
nudges you to `rm` it after 14 days.

## Compact recovery protocol

After a compact, the first thing to do:

1. Read `memory/.compact-checkpoint.md` (the `pre-compact` hook wrote it — branch + dirty files).
2. Grep recent memory for task-specific context: `ls -t memory/*.md | head -5`.
3. Restate the current goal in one sentence before continuing.
