#!/usr/bin/env bash
# scripts/hooks/scan-on-edit.sh: run scripts/directory-scan.sh on a skill or
# guide right after an agent edits it, so a finding shows up at the edit and
# not after a push. Wired as a PostToolUse hook from .claude/settings.json
# (Claude Code) and as a postToolUse hook from .github/hooks/platform-skills.json
# (Copilot).
#
#   bash scripts/hooks/scan-on-edit.sh --platform=claude|copilot < payload
#
# Scope: Markdown under skills/ and references/ that still exists. Scanner exit
# 1 is a finding, reported to the model; exit 2 is the scanner's own failure,
# reported as a warning. Prints a report or nothing, and always exits 0.
set -u

case "${BASH_SOURCE[0]}" in
  */*) here="${BASH_SOURCE[0]%/*}" ;;
  *) here=. ;;
esac
# shellcheck source=scripts/hooks/lib.sh
. "$here/lib.sh" || { echo "platform-skills hook: cannot load $here/lib.sh" >&2; exit 0; }

hook_init "$@"
paths="$(hook_paths)" || exit 0
[ -n "$paths" ] || exit 0
cd "$HOOK_ROOT" 2>/dev/null || { hook_warn "cannot enter $HOOK_ROOT; scan skipped"; exit 0; }

findings=""
while IFS= read -r path; do
  case "$path" in skills/?*.md | references/?*.md) ;; *) continue ;; esac
  [ -f "$path" ] || continue
  out="$(bash scripts/directory-scan.sh "$path" </dev/null 2>/dev/null)"
  rc=$?
  case "$rc" in
    0) ;;
    1) findings="$findings$out"$'\n' ;;
    *) hook_warn "scripts/directory-scan.sh failed on $path (exit $rc); it was not checked" ;;
  esac
done <<<"$paths"

[ -n "$findings" ] || exit 0
# The fix comes first, so a report cut to Copilot's 10 KB still carries it.
hook_context "The Claude plugin directory refuses this text. Use a YOUR_<NAME> placeholder instead of a credential variable, link the tool's install docs instead of a download-and-run command, and drop text that approves tool calls or loosens permission prompts (CLAUDE.md, \"Shipped Markdown\").
scripts/directory-scan.sh findings in the file you just edited:
${findings%$'\n'}"
exit 0
