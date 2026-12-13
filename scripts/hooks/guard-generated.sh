#!/usr/bin/env bash
# scripts/hooks/guard-generated.sh: refuse agent edits to the generated plugin
# folders. Wired as a PreToolUse hook from .claude/settings.json (Claude Code)
# and as a preToolUse hook from .github/hooks/platform-skills.json (Copilot).
#
#   bash scripts/hooks/guard-generated.sh --platform=claude|copilot < payload
#
# plugins/platform-skills/ and plugins/directory/ are built by scripts, and only
# a release PR rebuilds them (CLAUDE.md). The guard stops mistakes; it is not a
# security boundary: a shell command can still write there, and the build
# scripts have to. A person who means to hand-edit sets
# PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1 when starting the tool. Agents don't.
#
# Prints a deny reply or nothing, and always exits 0 (see lib.sh).
set -u

case "${BASH_SOURCE[0]}" in
  */*) here="${BASH_SOURCE[0]%/*}" ;;
  *) here=. ;;
esac
# shellcheck source=scripts/hooks/lib.sh
. "$here/lib.sh" || { echo "platform-skills hook: cannot load $here/lib.sh" >&2; exit 0; }

hook_init "$@"
[ "${PLATFORM_SKILLS_ALLOW_GENERATED_EDITS:-}" = 1 ] && exit 0

paths="$(hook_paths)" || exit 0
while IFS= read -r path; do
  case "$path" in
    plugins/platform-skills/* | plugins/directory/*)
      hook_deny "$path is generated: plugins/platform-skills/ is built by scripts/build-plugin.sh and plugins/directory/ by scripts/build-directory-plugins.sh. Edit the source in skills/, references/ or examples/ instead; these folders are rebuilt only in a release PR. Don't reach this folder another way, such as through the shell."
      exit 0
      ;;
  esac
done <<<"$paths"
exit 0
