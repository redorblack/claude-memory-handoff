#!/usr/bin/env bash
#
# handoff-nudge.sh — a *light* UserPromptSubmit hook for claude-memory-handoff.
#
# WHAT IT DOES
#   Reads the user's prompt from stdin. If it sounds like "clocking out" (wrapping up
#   for the day), it prints ONE line reminding the model to write project_wip_handoff.md.
#   If it sounds like "clocking in" (resuming prior work), it reminds the model to recover
#   context from memory first. Otherwise it stays completely silent.
#
# WHAT IT DOES NOT DO (security contract — see SECURITY.md)
#   - No network access. It never calls curl/wget or any remote endpoint.
#   - No file writes. It only reads stdin and writes to stdout. It NUDGES; it does NOT
#     write the handoff itself — the content stays a human judgment call.
#   - No arbitrary execution of prompt content. The prompt is only pattern-matched.
#
# ENABLE
#   cp hooks/hooks.json.example hooks/hooks.json   (off by default)

set -euo pipefail

# --- Read the incoming payload (JSON on stdin). Fall back to empty on no input.
payload="$(cat 2>/dev/null || true)"

# --- "Clocking out" — wrapping up, handing off to next time (zh-CN + EN).
clockout='收工|下班|明天继续|明天再|先到这|先这样|clock ?out|wrap(ping)? ?up|call it a day|stop(ping)? for (the day|now)'

# --- "Clocking in" — resuming, picking up where we left off (zh-CN + EN).
clockin='接着做|接着写|接着弄|开工|继续|resume|pick (this|it|things) ?up|back to work|where (i|we) left off'

# Clock-out wins if both match (e.g. "明天继续" contains "继续") — check it first and return.
if echo "$payload" | grep -qiE "$clockout"; then
  echo "[handoff] Sounds like you're wrapping up. Per memory-discipline, write project_wip_handoff.md now (task / progress / uncommitted / next steps / gotchas) so the next SessionStart resurfaces it as focus:. Delete it once the task is done."
  exit 0
fi

if echo "$payload" | grep -qiE "$clockin"; then
  echo "[handoff] Sounds like you're picking up prior work. Recover context BEFORE acting: read memory/project_wip_handoff.md and skim the latest memory/.session-*.md, then restate the goal in one sentence."
fi

exit 0
