# claude-memory-handoff

> Cross-session & cross-compact **continuity** for [Claude Code](https://docs.claude.com/en/docs/claude-code),
> built on native memory.

**English** · [简体中文](./README.zh-CN.md)

---

## What it is

Long tasks span more than one session — and more than one compaction. Claude Code has a native
per-project memory dir, but nothing fills it or reads it back for you. `claude-memory-handoff` is
**four small hooks** that do exactly that, and nothing else:

```
        ┌─ PostToolUse ──────────── session-observe.sh  → /tmp/claude-obs-<sid>.jsonl
        │                                                   (lightweight activity log)
        │
   this ├─ PreCompact ────────────── pre-compact.sh     → memory/.compact-checkpoint.md
session │                                                   (survives compaction)
        │
        └─ Stop ───────────────────── session-end.sh    → memory/.session-<date>.md
                                                            + MEMORY.md index

   next ── SessionStart ───────────── session-start.sh  ← reads the freshest of:
session                                                    1. compact checkpoint (≤48h)
                                                           2. last session summary (≤3d)
                                                           3. WIP handoff (≤14d)
                                                    → injects them as recovery context
```

The design is **minimal on purpose**: it records *what happened* and surfaces it next time. It
does **not** grade your work, learn your habits, or write to any knowledge base (see the scope
guarantees in [`SECURITY.md`](./SECURITY.md)).

## The three recovery signals

`session-start.sh` injects at most three one-line segments, each behind a freshness gate so stale
context never leaks into a new session:

| Segment | Source | Freshness | Meaning |
|---|---|---|---|
| `recovery:` | `.compact-checkpoint.md` | ≤ 48h | you compacted recently — here's where you were |
| `prev-session:` | latest `.session-<date>.md` | ≤ 3 days | what the last session touched |
| `focus:` | `project_wip_handoff.md` | ≤ 14 days | the task you explicitly handed off to yourself |

## Install

Standard Claude Code plugin:

```bash
git clone https://github.com/redorblack/claude-memory-handoff.git
```

Point Claude Code at the cloned dir (it contains `.claude-plugin/plugin.json` and `hooks/`), or
copy `hooks/*.sh` next to your own hooks.

## Enable (opt-in — off by default)

The hooks **write files** (that's the point), so they do nothing until you opt in:

```bash
cp hooks/hooks.json.example hooks/hooks.json
```

**Read [`SECURITY.md`](./SECURITY.md) first.** It lists every file each hook reads and writes.
The short version: everything is local, under `$HOME/.claude` and `/tmp`; no network, no
telemetry, no execution of your input.

## Writing the handoff (the one manual part)

`session-start.sh` *reads* `project_wip_handoff.md`, but **no hook writes it** — a handoff is a
human judgment ("here's what I'd tell myself tomorrow"), not something to auto-generate. Write it
yourself when you stop mid-task. The bundled rule
[`references/memory-discipline.md`](./references/memory-discipline.md) gives the trigger and a
template, and its path is `<your project memory dir>/project_wip_handoff.md` (delete it when the
task is done).

> **Known gap / good first PR:** a scoped, opt-in `project_wip_handoff.md` writer. See
> `CONTRIBUTING.md`.

## Security & publishing safely

Distilled from a private workflow, so it ships a sanitize gate:

```bash
scripts/sanitize-check.sh     # exit 0 = clean, exit 3 = do NOT publish
```

Put org-specific terms in `scripts/.denylist` (git-ignored; copy `scripts/denylist.example`).

## License

[MIT](./LICENSE)
