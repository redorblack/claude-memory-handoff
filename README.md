# claude-memory-handoff

> Cross-session & cross-compact **continuity** for [Claude Code](https://docs.claude.com/en/docs/claude-code),
> built on native memory.

**English** · [简体中文](./README.zh-CN.md)

---

## What it is

Long tasks span more than one session — and more than one compaction. Claude Code has a native
per-project memory dir, but nothing fills it or reads it back for you. `claude-memory-handoff` is
**four continuity hooks** — plus one optional handoff nudge — that do exactly that:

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

## ✨ Highlights

- **Freshness-gated recovery (48h / 3d / 14d)** — each signal decays on its own clock, so stale
  context never leaks into a new session and misleads you. The anti-"memory-pollution" design.
- **A checkpoint that survives lossy compaction** — `PreCompact` drops a structured record *before*
  the summary throws detail away; `SessionStart` reads it back.
- **Zero dependency, plain markdown** — no SQLite / vector store / worker / port / network; the whole
  "database" is a handful of `.md` files you can `git diff`, grep, or hand-edit.
- **Machine records the mechanical, you record the judgment** — hooks auto-write branch / dirty files
  / session summary; the handoff stays yours, the nudge only reminds you at clock-out, never writes it.

## 🚀 Quick start

1. **Clone & point** — `git clone`, then point Claude Code at the dir (it has
   `.claude-plugin/plugin.json` and `hooks/`).
2. **Enable (opt-in)** — `cp hooks/hooks.json.example hooks/hooks.json`. The hooks write files, so
   nothing happens until you opt in. Read [`SECURITY.md`](./SECURITY.md) first.
3. **Just work** — on each tool call / compaction / session end, the hooks auto-write an activity log,
   a compact checkpoint, and a session summary + `MEMORY.md` index.
4. **Write the handoff at clock-out** — say you're wrapping up (收工 / 下班 / 明天继续) and
   `handoff-nudge` reminds you to leave a line in `project_wip_handoff.md` ("what would I tell myself
   tomorrow"). You write it — it's never auto-generated.
5. **Auto-recover next time** — the next session's `SessionStart` injects `recovery:` /
   `prev-session:` / `focus:` context behind freshness gates.
6. **Sanitize before publishing** — run `scripts/sanitize-check.sh` before pushing to a public repo
   (exit 3 = do not publish).

> See the **Install**, **Enable**, and **Writing the handoff** sections below for detail.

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

## Writing the handoff (the human-in-the-loop part)

`session-start.sh` *reads* `project_wip_handoff.md`, but **no hook writes it** — a handoff is a
human judgment ("here's what I'd tell myself tomorrow"), not something to auto-generate. What the
optional **`handoff-nudge`** hook does is *remind* you at the right moment: when your prompt sounds
like clocking out (收工 / 下班 / 明天继续) it nudges you to write the handoff; when it sounds like
clocking in (继续 / 开工 / 接着做) it nudges the model to recover context first. The content is
still yours to write. The bundled rule
[`references/memory-discipline.md`](./references/memory-discipline.md) gives the triggers and a
template; the file lives at `<your project memory dir>/project_wip_handoff.md` (delete it when done).

> **Known gap / good first PR:** the nudge reminds, but there's still no *scoped auto-writer* for
> `project_wip_handoff.md`. See `CONTRIBUTING.md`.

## How it compares

Cross-session continuity is one of the most-requested things in Claude Code, so this is a
**crowded space**, not a blank one. Two mainstream patterns exist, both converging on local
markdown + lifecycle hooks:

- **Auto-memory flow** — e.g. [claude-mem](https://github.com/thedotmack/claude-mem): hooks
  auto-capture / compress / inject, backed by a local SQLite DB (optional vectors).
- **Explicit-handoff flow** — e.g. [Superpowers](https://github.com/obra/superpowers),
  [thepushkarp/handoff](https://github.com/thepushkarp/handoff),
  [claude-handoff](https://github.com/REMvisual/claude-handoff): a slash/skill command writes a
  structured handoff markdown you control.

This plugin sits **between** the two — hooks auto-write the mechanical records, the handoff stays a
deliberate human note. At a glance:

| vs | You gain | You give up |
|---|---|---|
| **claude-mem** (auto / SQLite) | plain markdown you can read, grep & `git diff`; no DB, no background worker, no open port, no network | semantic search, automatic summary compression |
| **handoff-plugin crowd** (manual) | automatic PreCompact checkpoint + session summary + clock-in/out nudge | a fully automatic handoff writer (still your 30 seconds) |

### The design bet: why a handoff, not a smarter auto-summary

An auto-summary can tell you *which files changed*. It **cannot** tell you what you were stuck on,
what you'd already decided, or what you meant to do next — that lives only in your head, and it's the
most valuable thing to carry across a break. Chasing an ever-smarter machine summary is chasing a
target that's always one inference short.

So this plugin splits the job by who's actually good at it:

- **The machine records the mechanical** — branch, dirty files, files touched, a pre-compact
  checkpoint. Automatic, via hooks, zero effort.
- **You record the judgment** — the handoff. The nudge just taps you on the shoulder the moment you
  clock out ("30 seconds: what's left, what's the trap?"). It never writes it for you, because a
  *faked* judgment is worse than none.

That's the whole thesis: **don't automate the part that's worth thinking about.**

### What makes it tick

- **Freshness-gated recovery (48h / 3d / 14d)** — the one trick the others rarely bother with. It
  does *not* dump all memory into a new session. Each signal decays on its own clock: a compact
  checkpoint stays relevant ~48h, a session summary 3 days, a handoff 14 — so **stale context can
  never leak in and mislead you.** This is the anti-"memory-pollution" design.
- **A checkpoint that survives lossy compaction** — `PreCompact` drops a structured record (branch +
  dirty files) *before* Claude Code's summary throws detail away; `SessionStart` reads it back.
- **Zero dependency, plain markdown** — no SQLite, no vector store, no worker, no port, no network.
  The entire "database" is a handful of `.md` files you can `git diff`, grep, or hand-edit.
- **CJK-aware compact timing** — the compact guidance factors in CJK/English token ratio (CJK is far
  less token-efficient, so it should compact sooner). A nicety for non-English workflows.

### Where it's weaker (be honest)

- **No semantic search.** Recall is grep + freshness gates, not vector/FTS retrieval. claude-mem wins
  when you need "find that thing I did three weeks ago."
- **Shallow session summary.** It records *which* files were touched, not a semantic diff of *what*
  changed — a breadcrumb, not a changelog.
- **The nudge is keywords, not understanding.** Clock-out/in detection is regex; it can misfire on an
  unrelated "继续" or miss a phrasing it doesn't know.
- **Per-session by design, not a knowledge base.** It carries work state across a break; it is not a
  long-term project fact store (use a general framework below for that).

**Not competitors:** general memory frameworks ([mem0](https://mem0.ai),
[Letta](https://github.com/letta-ai/letta), the official
[knowledge-graph memory server](https://www.npmjs.com/package/@modelcontextprotocol/server-memory))
solve a *different* problem — remembering facts about the world/user via LLM-driven tool calls,
usually over a vector/graph DB. This plugin remembers *your work state*. Use both.

## Security & publishing safely

Distilled from a private workflow, so it ships a sanitize gate:

```bash
scripts/sanitize-check.sh     # exit 0 = clean, exit 3 = do NOT publish
```

Put org-specific terms in `scripts/.denylist` (git-ignored; copy `scripts/denylist.example`).

## License

[MIT](./LICENSE)
