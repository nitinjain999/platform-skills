# shellcheck shell=bash
# scripts/hooks/lib.sh: shared code for the maintainer hooks. Sourced, not run.
#
# Reads one hook payload from Claude Code or Copilot, finds the files the tool
# call touches, and writes the reply in that tool's format. See
# docs/specs/2026-12-13-maintainer-automations-design.md.
#
# The contract every hook keeps: at most one JSON line on stdout, and exit 0.
# On its own errors a hook prints one "platform-skills hook: " line on stderr
# and steps aside. Copilot denies a call whose hook exits non-zero, so a hook
# that failed loudly would block every edit. No hook ever prints an allow.
#
# Bash 3.2 compatible (macOS): no mapfile, no associative arrays.

export LC_ALL=C
# Copilot runs the hooks by a relative path: a CDPATH from the person's
# environment would send the cd below to another folder.
unset CDPATH

case "${BASH_SOURCE[0]}" in
  */*) HOOK_LIB_DIR="${BASH_SOURCE[0]%/*}" ;;
  *) HOOK_LIB_DIR=. ;;
esac

hook_warn() {
  printf 'platform-skills hook: %s\n' "$1" >&2
}

# hook_init "$@": read --platform and the payload on stdin. Exits 0 (the hook
# steps aside) when the call cannot or should not be checked.
hook_init() {
  local arg
  HOOK_PLATFORM=""
  for arg in "$@"; do
    case "$arg" in --platform=*) HOOK_PLATFORM="${arg#--platform=}" ;; esac
  done
  HOOK_ROOT="$(cd "$HOOK_LIB_DIR/../.." 2>/dev/null && pwd)" || HOOK_ROOT=""
  HOOK_ROOT_PHYS="$(cd "$HOOK_LIB_DIR/../.." 2>/dev/null && pwd -P)" || HOOK_ROOT_PHYS=""
  # cat, not read -d '': from a pipe, read takes one byte per system call, and
  # a large Write would use up the guard's time limit before any check.
  HOOK_PAYLOAD="$(cat)"

  if [ -n "${PLATFORM_SKILLS_HOOK_LOG:-}" ]; then
    { printf '%s' "$HOOK_PAYLOAD" | tr '\r\n' '  '; printf '\n'; } >> "$PLATFORM_SKILLS_HOOK_LOG" 2>/dev/null \
      || hook_warn "cannot write the payload log $PLATFORM_SKILLS_HOOK_LOG"
  fi

  case "$HOOK_PLATFORM" in
    claude | copilot) ;;
    *) hook_warn "unknown --platform '$HOOK_PLATFORM' (want claude or copilot); check skipped"; exit 0 ;;
  esac
  if ! command -v jq >/dev/null 2>&1; then
    hook_warn "jq is not installed, so the repository's edit checks are off; install jq"
    exit 0
  fi
  if [ -z "$HOOK_ROOT" ]; then
    hook_warn "cannot find the repository root from $HOOK_LIB_DIR; check skipped"
    exit 0
  fi
  if ! jq -e 'type == "object"' >/dev/null 2>&1 <<<"$HOOK_PAYLOAD"; then
    hook_warn "the hook payload is not a JSON object; check skipped"
    exit 0
  fi
  # Copilot also reads .claude/settings.json. Claude Code always sends
  # transcript_path and Copilot doesn't, so a Claude-wired hook without it is
  # Copilot's second run: leave the call to the .github/hooks wiring.
  if [ "$HOOK_PLATFORM" = claude ] && ! jq -e 'has("transcript_path")' >/dev/null 2>&1 <<<"$HOOK_PAYLOAD"; then
    exit 0
  fi
}

# The absolute, lexically normalised path of every file an edit call names: no
# symlink resolution, "." and ".." collapsed, relative paths taken from cwd.
# Only the edit tools count, even if a wiring has no matcher, and
# str_replace_editor's "view" is a read. Patch headers count only in apply_patch,
# so a file whose text shows a patch is not taken for one. A path with a
# newline in it is dropped: it can't be printed one per line.
HOOK_JQ_PATHS='
def args: (.toolArgs // .tool_input // {}) | if type == "string" then (try fromjson catch {}) else . end;
def norm: split("/") | reduce .[] as $s ([]; if $s == "" or $s == "." then . elif $s == ".." then .[:-1] else . + [$s] end) | "/" + join("/");
def edit_tools: ["Edit", "Write", "MultiEdit", "NotebookEdit", "edit", "create", "apply_patch", "str_replace_editor"];
((.tool_name // .toolName // "") | if type == "string" then . else "" end) as $tool
| if $tool != "" and (any(edit_tools[]; . == $tool) | not) then empty
  elif (args | if type == "object" then .command else null end) == "view" then empty
  else
    (if (.cwd | type) == "string" and (.cwd | startswith("/")) then .cwd
     elif (.cwd | type) == "string" then $root + "/" + .cwd
     else $root end) as $cwd
    | [ (.tool_input | objects | .file_path, .notebook_path),
        (args | objects | .path, .file_path, .filePath),
        (if $tool == "apply_patch" then
           ((.toolArgs, .tool_input, args) | .. | strings | split("\n")[]
            | capture("^\\*\\*\\* (?:(?:Add|Update|Delete) File|Move to): (?<p>.+)$")? | .p)
         else empty end) ]
    | map(select(type == "string" and length > 0 and (contains("\n") | not))
          | if startswith("/") then . else $cwd + "/" + . end | norm)
    | unique | .[]
  end
'

# hook__relative ABS: print ABS relative to the repository root, or fail when
# it is outside. Tries the root as the hook sees it, then its physical form,
# then the physical form of the path's nearest existing folder, so a
# repository reached through a symlink still matches.
hook__relative() {
  local abs="$1" dir rest="" phys up
  case "$abs" in
    /*) ;;
    *) return 1 ;;
  esac
  case "$abs" in
    "$HOOK_ROOT"/*) printf '%s\n' "${abs#"$HOOK_ROOT"/}"; return 0 ;;
    "$HOOK_ROOT_PHYS"/*) printf '%s\n' "${abs#"$HOOK_ROOT_PHYS"/}"; return 0 ;;
  esac
  dir="$abs"
  while [ -n "$dir" ] && [ ! -d "$dir" ]; do
    up="${dir%/*}"
    [ "$up" != "$dir" ] || return 1
    rest="/${dir##*/}$rest"
    dir="$up"
  done
  phys="$(cd "${dir:-/}" 2>/dev/null && pwd -P)" || return 1
  phys="${phys%/}$rest"
  case "$phys" in
    "$HOOK_ROOT_PHYS"/*) printf '%s\n' "${phys#"$HOOK_ROOT_PHYS"/}"; return 0 ;;
  esac
  return 1
}

# hook_paths: the repository-relative paths the call touches, one per line,
# unique. Paths outside the repository are left out.
hook_paths() {
  local list abs
  if ! list="$(jq -r --arg root "$HOOK_ROOT" "$HOOK_JQ_PATHS" 2>/dev/null <<<"$HOOK_PAYLOAD")"; then
    hook_warn "cannot read the file paths in the hook payload; check skipped"
    return 1
  fi
  [ -n "$list" ] || return 0
  while IFS= read -r abs; do
    hook__relative "$abs" || true
  done <<<"$list" | sort -u
}

# hook_deny REASON: refuse the call (PreToolUse / preToolUse).
hook_deny() {
  local out
  if [ "$HOOK_PLATFORM" = claude ]; then
    out="$(jq -cn --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}')"
  else
    out="$(jq -cn --arg r "$1" '{permissionDecision: "deny", permissionDecisionReason: $r}')"
  fi || { hook_warn "cannot write the deny reply"; return 1; }
  printf '%s\n' "$out"
}

# hook__context_json: the reply for the text on stdin. The text goes through
# stdin, not --arg: a long report would pass the argument size limit.
hook__context_json() {
  if [ "$HOOK_PLATFORM" = claude ]; then
    jq -Rsc '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: .}}'
  else
    jq -Rsc '{additionalContext: .}'
  fi
}

# hook_context TEXT: tell the model something after the call (PostToolUse /
# postToolUse). Copilot takes at most 10 KB, so the whole line is kept within
# 10240 bytes, and cut text ends with "[truncated]". Claude Code gets the same
# cut: a report that long is a flood, not more help.
HOOK_CONTEXT_MAX=10240
hook_context() {
  local text="$1" out keep cut tail=$'\n[truncated]'
  keep=${#text}
  cut="$text"
  if [ "$keep" -gt "$HOOK_CONTEXT_MAX" ]; then
    keep=$((HOOK_CONTEXT_MAX - 128))
    cut="${text:0:keep}$tail"
  fi
  out="$(printf '%s' "$cut" | hook__context_json)" || { hook_warn "cannot write the report"; return 1; }
  while [ "${#out}" -gt "$HOOK_CONTEXT_MAX" ] && [ "$keep" -gt 0 ]; do
    # Escaping can make the JSON longer than the text: cut by the overshoot
    # plus a margin, and measure again.
    keep=$((keep - (${#out} - HOOK_CONTEXT_MAX) - ${#tail} - 16))
    [ "$keep" -gt 0 ] || keep=0
    out="$(printf '%s' "${text:0:keep}$tail" | hook__context_json)" || { hook_warn "cannot write the report"; return 1; }
  done
  printf '%s\n' "$out"
}
