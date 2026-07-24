#!/usr/bin/env bash
#
# sanitize-check.sh — pre-publish sensitivity gate for dev-flow-orchestrator.
#
# WHY
#   This plugin was distilled from a private, company-internal workflow. Before
#   pushing anything public, this gate scans the tree for identifiers that must
#   never leak: internal ticket IDs, non-example emails, secret-shaped strings,
#   private hostnames/IPs, and any project-specific terms you list locally.
#
# WHAT IT SCANS
#   Only files that would ACTUALLY be published: inside a git repo it scans
#   git-tracked files plus untracked-but-not-ignored files (so IDE cruft like
#   .idea/, node_modules/, and anything in .gitignore is never flagged). Outside
#   a git repo it walks the filesystem with sensible excludes.
#
# CONVENTION
#   Exit 0  = clean.
#   Exit 3  = at least one hit found (hard fail — do NOT publish). Mirrors the
#             "sanitize guard, exit 3" convention so CI / pre-push hooks can gate on it.
#
# IMPORTANT — no company names live in THIS file (a public denylist would itself
#   leak them). Company-specific terms go in scripts/.denylist (gitignored). This
#   script ships only GENERIC, shape-based patterns plus that optional external list.
#
# PORTABILITY — POSIX ERE only (no \b, no lookahead). Works on BSD grep (macOS),
#   GNU grep (Linux/CI), and ugrep. bash 3.2 compatible (no mapfile).
#
# USAGE
#   scripts/sanitize-check.sh              # scan whole repo (git-aware)
#   scripts/sanitize-check.sh path/to/dir  # scan a subtree
#
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
DENYLIST="$(cd "$(dirname "$0")" && pwd)/.denylist"
hits=0

# --- Build the list of files that would actually be published. -----------------
if git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  SCAN_MODE="git-tracked + untracked (honors .gitignore)"
  FILES="$( ( cd "$ROOT" && { git ls-files; git ls-files --others --exclude-standard; } ) \
            | sed "s#^#$ROOT/#" )"
else
  SCAN_MODE="filesystem walk (not a git repo)"
  FILES="$(find "$ROOT" -type f \
            -not -path '*/.git/*' -not -path '*/.idea/*' \
            -not -path '*/.vscode/*' -not -path '*/node_modules/*')"
fi
# The gate must never flag itself.
FILES="$(printf '%s\n' "$FILES" | grep -vE '/(sanitize-check\.sh|\.denylist|denylist\.example)$' || true)"

# report LABEL PATTERN [ALLOW_REGEX] [GREP_FLAGS]
#   Flags matches of PATTERN, minus lines also matching ALLOW_REGEX (whitelist).
#   GREP_FLAGS defaults to "-i" (case-insensitive); pass "" for case-sensitive.
report() {
  local label="$1" pat="$2" allow="${3:-}" flags="${4:--i}" out
  [ -z "$FILES" ] && return 0
  out="$(printf '%s\n' "$FILES" | tr '\n' '\0' \
         | xargs -0 grep -HnE $flags "$pat" 2>/dev/null || true)"
  if [[ -n "$allow" && -n "$out" ]]; then
    out="$(printf '%s\n' "$out" | grep -viE "$allow" || true)"
  fi
  if [[ -n "$out" ]]; then
    echo "── HIT: $label ─────────────────────────────"
    printf '%s\n\n' "$out"
    hits=$((hits + 1))
  fi
}

echo "Scanning: $ROOT"
echo "Mode:     $SCAN_MODE"
echo

# 1) Internal ticket IDs like ABC-1234 — UPPERCASE only (case-SENSITIVE, so lowercase
#    tokens like jbr-17 / utf-8 don't false-positive). Whitelist documented placeholders.
report "ticket-id shape (ABC-1234)" '[A-Z]{2,6}-[0-9]{2,6}' '(PROJ-[0-9]|ABC-1234)' ''

# 2) Real-looking emails (allow example.com/.org placeholders).
report "email address" '[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}' '@example\.(com|org)'

# 3) Secret-shaped strings.
report "AWS-style access key"      'AKIA[0-9A-Z]{16}' '' ''
report "generic secret assignment" '(secret|password|passwd|token|api[_-]?key)[[:space:]]*[:=][[:space:]]*[^[:space:]\"]{8,}'
report "private key header"        'BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY' '' ''

# 4) Private hostnames / IPs.
report "private IPv4"      '(10\.[0-9]{1,3}|192\.168|172\.(1[6-9]|2[0-9]|3[01]))\.[0-9]{1,3}\.[0-9]{1,3}'
report "internal hostname" 'https?://[a-z0-9.-]+\.(internal|corp|local|intra)'

# 5) Project-specific denylist (one ERE per line; # = comment). gitignored.
if [[ -f "$DENYLIST" ]]; then
  echo "Applying local denylist: $DENYLIST"
  while IFS= read -r term; do
    [[ -z "$term" || "$term" == \#* ]] && continue
    report "denylist term: $term" "$term"
  done < "$DENYLIST"
else
  echo "NOTE: no scripts/.denylist found — add your company-specific terms there"
  echo "      (copy scripts/denylist.example). Generic checks still ran."
fi

echo
if [[ "$hits" -gt 0 ]]; then
  echo "FAILED — $hits category(ies) matched. Do NOT publish until resolved."
  exit 3
fi
echo "CLEAN — no sensitive patterns found."
exit 0
