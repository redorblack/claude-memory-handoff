#!/bin/bash
# Stop hook: write a dated session summary to native memory + update the MEMORY.md index.
# Reads the observation log left by session-observe.sh, extracts the files touched this
# session, and records a summary so the next SessionStart can surface it as `prev-session`.
#
# Scope note: this is a DELIBERATELY MINIMAL summary writer. It does NOT do behavioral
# learning, verification gating, or case detection — those belong to other tools. It only
# records "what happened" for continuity. It WRITES files under $MEMORY_DIR — see SECURITY.md.

INPUT=$(cat)

PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null)
# Not a git repo → nothing to record
if [ -z "$PROJECT_ROOT" ]; then
  echo '{"continue":true,"suppressOutput":true}'
  exit 0
fi

PROJ_NAME=$(echo "$PROJECT_ROOT" | sed 's|/|-|g')
MEMORY_DIR="$HOME/.claude/projects/${PROJ_NAME}/memory"
mkdir -p "$MEMORY_DIR" 2>/dev/null

echo "$INPUT" | env MEMORY_DIR="$MEMORY_DIR" PROJECT="$(basename "$PROJECT_ROOT")" DATE="$(date +%Y-%m-%d)" python3 -c '
import sys, json, os, hashlib, datetime

try:
    data = json.load(sys.stdin)
except Exception:
    data = {}

# Resolve the obs file the same way session-observe.sh named it
session_id = data.get("session_id", "") or ""
if not session_id:
    cwd = data.get("cwd", "") or "/tmp"
    session_id = hashlib.md5(cwd.encode()).hexdigest()[:8]
obs_file = f"/tmp/claude-obs-{session_id}.jsonl"

# Collect files edited/written this session (dedup, keep order)
touched, seen = [], set()
if os.path.exists(obs_file):
    with open(obs_file) as f:
        for line in f:
            try:
                o = json.loads(line)
            except Exception:
                continue
            if o.get("tool") in ("Edit", "Write", "NotebookEdit"):
                fp = o.get("file_path") or ""
                if fp and fp not in seen:
                    seen.add(fp)
                    touched.append(os.path.basename(fp))

def cleanup():
    try:
        os.remove(obs_file)
    except OSError:
        pass

# Nothing changed → do not write a summary, just clean up
if not touched:
    cleanup()
    print(json.dumps({"continue": True, "suppressOutput": True}))
    sys.exit(0)

memory_dir = os.environ["MEMORY_DIR"]
date = os.environ["DATE"]
project = os.environ["PROJECT"]
ts = datetime.datetime.now().isoformat(timespec="seconds")
session_file = os.path.join(memory_dir, f".session-{date}.md")
index_file = os.path.join(memory_dir, "MEMORY.md")

files_line = ", ".join(touched[:30]) + ("" if len(touched) <= 30 else f", … (+{len(touched)-30})")
body = f"""---
name: session-{date}
description: Session summary {date} — {project}
metadata:
  type: project
  session_time: {ts}
---

## Session {date} — {project}

- **Files touched ({len(touched)})**: {files_line}

## Next Steps
<!-- fill in before you stop: what is left, what to check first next time -->
"""
with open(session_file, "w") as f:
    f.write(body)

# Update MEMORY.md index with a one-line pointer (idempotent per date)
line = f"- [Session {date}](.session-{date}.md) — {len(touched)} files touched\n"
existing = ""
if os.path.exists(index_file):
    with open(index_file) as f:
        existing = f.read()
if f".session-{date}.md" not in existing:
    with open(index_file, "a") as f:
        if not existing:
            f.write("# Memory Index\n\n")
        f.write(line)

cleanup()
print(json.dumps({"continue": True, "suppressOutput": True}))
' 2>/dev/null || echo '{"continue":true,"suppressOutput":true}'
