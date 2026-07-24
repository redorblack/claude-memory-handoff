#!/bin/bash
# PostToolUse hook: accumulate lightweight session observations for the Stop hook.
# Writes one JSONL line per tool call, isolated per session_id, capped at 500KB.
# This is the sole data source for session-end.sh. Data stays in /tmp, never sent anywhere.

INPUT=$(cat)
MAX_SIZE=524288  # 500KB cap

echo "$INPUT" | python3 -c "
import sys, json, os, datetime

try:
    data = json.load(sys.stdin)
except:
    sys.exit(0)

# Name the obs file by session_id, fall back to a hash of cwd
session_id = data.get('session_id', '') or ''
if not session_id:
    import hashlib
    cwd = data.get('cwd', '') or '/tmp'
    session_id = hashlib.md5(cwd.encode()).hexdigest()[:8]

obs_file = f'/tmp/claude-obs-{session_id}.jsonl'

obs = {
    'ts': datetime.datetime.utcnow().isoformat() + 'Z',
    'tool': data.get('tool_name', 'unknown'),
    'dur_ms': data.get('tool_duration_ms', 0) or 0,
    'file_path': (data.get('tool_input', {}).get('file_path', '') or '')[:200],
}
obs['exit_code'] = (data.get('tool_result', {}) or {}).get('exit_code', 0) or 0

tool_input = data.get('tool_input', {}) or {}
cmd = tool_input.get('command', '') or ''
obs['cmd'] = cmd[:200]

# Size control: archive when over cap
try:
    if os.path.exists(obs_file) and os.path.getsize(obs_file) > $MAX_SIZE:
        arch = obs_file + '.archived'
        if os.path.exists(arch):
            os.remove(arch)
        os.rename(obs_file, arch)
except OSError:
    pass

try:
    with open(obs_file, 'a') as f:
        f.write(json.dumps(obs, ensure_ascii=False) + '\n')
except OSError:
    pass
" 2>/dev/null

exit 0
