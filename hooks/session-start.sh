#!/bin/bash
# SessionStart hook: inject minimal recovery context only.
# Strategy: inject ONLY 3 segments, all gated by freshness:
#   1. recovery     — compact checkpoint within 48h
#   2. prev-session — session summary within 3 days, real content (not headings)
#   3. focus        — WIP handoff within 14 days
# Deliberately minimal: no health scans, no rule audits, no learning systems here —
# this plugin does exactly one thing (continuity) and nothing else.

PROJECT_ROOT=$(git rev-parse --show-toplevel 2>/dev/null)
CTX_PARTS=()

# Skip header injection entirely if not in a git repo
if [ -z "$PROJECT_ROOT" ]; then
  echo '{"continue":true,"suppressOutput":true}'
  exit 0
fi

PROJ_NAME=$(echo "$PROJECT_ROOT" | sed 's|/|-|g')
MEMORY_DIR="$HOME/.claude/projects/${PROJ_NAME}/memory"

# ========== 1. Compact checkpoint recovery (≤ 48h) ==========
COMPACT_CKPT="$MEMORY_DIR/.compact-checkpoint.md"
if [ -f "$COMPACT_CKPT" ]; then
  # find -mtime fails silently if mtime out of range, so only inject when fresh
  FRESH_CKPT=$(find "$COMPACT_CKPT" -mtime -2 2>/dev/null | head -1)
  if [ -n "$FRESH_CKPT" ]; then
    CKPT_TIME=$(grep "checkpoint_time:" "$COMPACT_CKPT" 2>/dev/null | head -1 | sed 's/.*checkpoint_time: //')
    CKPT_BRANCH=$(grep "branch:" "$COMPACT_CKPT" 2>/dev/null | head -1 | sed 's/.*branch: //')
    CTX_PARTS+=("recovery: compact checkpoint ${CKPT_TIME} | branch ${CKPT_BRANCH} | read memory/.compact-checkpoint.md")
  fi
fi

# ========== 2. Previous session summary (≤ 3 days) ==========
LATEST_SESSION=$(find "$MEMORY_DIR" -name ".session-*.md" -mtime -3 2>/dev/null | sort -r | head -1)
if [ -n "$LATEST_SESSION" ] && [ -f "$LATEST_SESSION" ]; then
  SESSION_DATE=$(basename "$LATEST_SESSION" .md | sed 's/^\.session-//')
  # Skip frontmatter (between first two `---`), then grab first real-content line
  SESSION_PREVIEW=$(awk '/^---$/{f++; next} f==2' "$LATEST_SESSION" 2>/dev/null \
    | grep -vE '^\s*$|^#' | head -1 | cut -c1-100)
  if [ -n "$SESSION_PREVIEW" ]; then
    CTX_PARTS+=("prev-session: ${SESSION_DATE} | ${SESSION_PREVIEW}")
  fi
fi

# ========== 3. WIP handoff (≤ 14 days) ==========
HANDOFF_FILE="$MEMORY_DIR/project_wip_handoff.md"
if [ -f "$HANDOFF_FILE" ]; then
  FRESH_HANDOFF=$(find "$HANDOFF_FILE" -mtime -14 2>/dev/null | head -1)
  if [ -n "$FRESH_HANDOFF" ]; then
    # Grab first non-empty, non-frontmatter, non-heading line
    FOCUS=$(awk '/^---$/{f++; next} f==2' "$HANDOFF_FILE" 2>/dev/null | grep -vE '^\s*$|^#' | head -1 | cut -c1-150)
    if [ -n "$FOCUS" ]; then
      CTX_PARTS+=("focus: ${FOCUS}")
    fi
  else
    # Stale handoff exists — gentle reminder to clean up (no content injection)
    CTX_PARTS+=("focus-stale: handoff older than 14d, run \`rm ${HANDOFF_FILE/$HOME/~}\` if task done")
  fi
fi

# ========== 4. /tmp cleanup (silent housekeeping) ==========
find /tmp -maxdepth 1 -name 'claude-obs-*.jsonl' -mmin +120 -delete 2>/dev/null
find /tmp -maxdepth 1 -name 'claude-obs-*.archived' -mmin +120 -delete 2>/dev/null
find "$MEMORY_DIR" -name ".session-*.md" -mtime +14 -delete 2>/dev/null

# ========== Output ==========
if [ ${#CTX_PARTS[@]} -gt 0 ]; then
  COMBINED=$(IFS=$'\n'; echo "${CTX_PARTS[*]}")
  COMBINED_ESC=$(echo "$COMBINED" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read().strip()))" 2>/dev/null)
  echo "{\"hookSpecificOutput\":{\"hookEventName\":\"SessionStart\",\"additionalContext\":${COMBINED_ESC}}}"
else
  echo '{"continue":true,"suppressOutput":true}'
fi
