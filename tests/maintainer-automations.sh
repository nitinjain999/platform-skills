#!/usr/bin/env bash
# tests/maintainer-automations.sh: the maintainer hooks, their wiring, and the
# maintainer skills and agent (docs/specs/2026-12-13-maintainer-automations-design.md).
#
# - The guard (scripts/hooks/guard-generated.sh) denies agent edits under
#   plugins/platform-skills/ and plugins/directory/, in both tools' formats, and
#   stays silent for everything else.
# - Every hook steps aside on its own errors: exit 0, one warning, no decision.
#   Copilot denies a call whose hook crashes, so a crash would block all edits.
# - No hook ever prints an allow decision: that would skip the person's prompts.
#
# Payloads are in tests/fixtures/hooks/; __ROOT__ becomes the test root. The
# Copilot ones follow the docs and were written by hand: replace them with
# payloads recorded through PLATFORM_SKILLS_HOOK_LOG (CONTRIBUTING.md).
# Run from the repository root: bash tests/maintainer-automations.sh
set -uo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR" || exit 1
FIX="$ROOT_DIR/tests/fixtures/hooks"
BASH_BIN="$(command -v bash)"
ERRORS=0
pass() { echo "  PASS: $1"; }
fail() { echo "  FAIL: $1"; ERRORS=$((ERRORS + 1)); }

command -v jq >/dev/null 2>&1 || { echo "jq is required to run these tests" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# make_root DIR: a minimal copy of the repository for the hooks to run in.
make_root() {
  mkdir -p "$1/scripts" "$1/plugins/directory/platform-cicd" "$1/skills/demo" "$1/references"
  cp -R scripts/hooks "$1/scripts/" 2>/dev/null || true
  cp scripts/directory-scan.sh "$1/scripts/"
  printf '# platform-cicd\n' > "$1/plugins/directory/platform-cicd/README.md"
  printf -- '---\nname: demo\ndescription: A clean demo skill.\n---\n\n# Demo\n\nRun `kubectl get pods`.\n' > "$1/skills/demo/SKILL.md"
}

# run_raw SCRIPT PLATFORM STDIN [HOOK_ROOT_DIR]: run a hook; sets RC, OUT and ERR.
run_raw() {
  local dir="${4:-$R}"
  OUT="$("$BASH_BIN" "$dir/scripts/hooks/$1" --platform="$2" <<<"$3" 2>"$TMP/err")"
  RC=$?
  ERR="$(<"$TMP/err")"
  case "$1" in guard-*) printf '%s\n' "$OUT" >> "$TMP/guard-out" ;; esac
}

# payload FIXTURE [PAYLOAD_ROOT]: the fixture with __ROOT__ replaced.
payload() {
  local body
  body="$(<"$FIX/$1.json")"
  printf '%s' "${body//__ROOT__/${2:-$R}}"
}

# run_hook SCRIPT PLATFORM FIXTURE [PAYLOAD_ROOT] [HOOK_ROOT_DIR]
run_hook() { run_raw "$1" "$2" "$(payload "$3" "${4:-$R}")" "${5:-$R}"; }

lines() { [ -z "$1" ] && echo 0 || printf '%s\n' "$1" | grep -c .; }
decision() { # decision PLATFORM: the permission decision in $OUT
  if [ "$1" = claude ]; then jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$OUT" 2>/dev/null
  else jq -r '.permissionDecision // empty' <<<"$OUT" 2>/dev/null; fi
}
expect_deny() { # expect_deny NAME PLATFORM
  if [ "$RC" -eq 0 ] && [ "$(decision "$2")" = deny ]; then pass "$1"
  else fail "$1: want a deny (rc=$RC, out=$OUT, err=$ERR)"; fi
}
expect_silent() { # expect_silent NAME
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ -z "$ERR" ]; then pass "$1"
  else fail "$1: want no output (rc=$RC, out=$OUT, err=$ERR)"; fi
}
expect_one_warning() { # expect_one_warning NAME [WORD]
  if [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ "$(lines "$ERR")" -eq 1 ] \
     && grep -q '^platform-skills hook: ' <<<"$ERR" && grep -q -- "${2:-}" <<<"$ERR"; then pass "$1"
  else fail "$1: want exit 0, no output and one warning${2:+ naming $2} (rc=$RC, out=$OUT, err=$ERR)"; fi
}

R="$TMP/repo"
make_root "$R"

echo "=== Guard: generated folders ==="
G=guard-generated.sh
run_hook $G claude claude-edit-generated
if [ "$RC" -eq 0 ] && [ "$(decision claude)" = deny ] \
   && [ "$(jq -r .hookSpecificOutput.hookEventName <<<"$OUT")" = PreToolUse ] \
   && grep -q 'scripts/build-directory-plugins.sh' <<<"$(jq -r .hookSpecificOutput.permissionDecisionReason <<<"$OUT")" \
   && grep -q 'through the shell' <<<"$(jq -r .hookSpecificOutput.permissionDecisionReason <<<"$OUT")"; then
  pass "guard: claude deny"
else
  fail "guard: claude deny (rc=$RC, out=$OUT, err=$ERR)"
fi
run_hook $G claude claude-edit-dotdot;        expect_deny "guard: dotdot" claude
run_hook $G copilot copilot-edit-object;      expect_deny "guard: copilot object" copilot
run_hook $G copilot copilot-create-string;    expect_deny "guard: copilot string toolArgs" copilot
run_hook $G copilot copilot-apply-patch;      expect_deny "guard: apply_patch second file" copilot
run_hook $G copilot copilot-subdir-cwd;       expect_deny "guard: relative to subfolder cwd" copilot
run_hook $G claude claude-edit-lookalike;     expect_silent "guard: look-alike prefix"
run_raw $G copilot "$(payload copilot-edit-object | jq -c '.toolArgs.path = "plugins/platform-skills-extra/x.md"')"
expect_silent "guard: look-alike prefix (platform-skills-extra)"
run_hook $G claude claude-edit-outside;       expect_silent "guard: outside repo"
run_hook $G claude claude-edit-skill;         expect_silent "guard: source file"
run_hook $G claude copilot-pascal;            expect_silent "guard: Copilot reading .claude/settings.json"

# Only edit tools count, and a view is not an edit, even with a matcher-less wiring.
run_raw $G copilot "$(payload copilot-edit-object | jq -c '.toolName = "str_replace_editor" | .toolArgs.command = "view"')"
expect_silent "guard: str_replace_editor view"
run_raw $G copilot "$(payload copilot-edit-object | jq -c '.toolName = "str_replace_editor" | .toolArgs.command = "str_replace"')"
expect_deny "guard: str_replace_editor str_replace" copilot
run_raw $G copilot "$(payload copilot-edit-object | jq -c '.toolName = "view"')"
expect_silent "guard: copilot read tool"
run_raw $G claude "$(payload claude-edit-generated | jq -c '.tool_name = "Read"')"
expect_silent "guard: claude read tool"
# Patch headers count only in apply_patch: a file that shows one doesn't edit it.
run_raw $G claude "$(payload claude-edit-skill | jq -c '.tool_name = "Write" | .tool_input.content = "Example:\n*** Update File: plugins/directory/platform-cicd/README.md\n"')"
expect_silent "guard: patch text inside a Write"

# A path with a newline in it must not make a hook loop until its timeout.
if command -v timeout >/dev/null 2>&1; then
  nl_payload="$(jq -nc --arg r "$R" '{cwd: $r, toolName: "edit", toolArgs: {path: "skills/a.md\nb.md"}}')"
  for h in guard-generated.sh scan-on-edit.sh; do
    OUT="$(timeout 5 "$BASH_BIN" "$R/scripts/hooks/$h" --platform=copilot <<<"$nl_payload" 2>"$TMP/err")"
    RC=$?
    ERR="$(<"$TMP/err")"
    expect_silent "$h: a path with a newline returns at once"
  done
else
  echo "  SKIP: timeout not installed (a path with a newline)"
fi

# The tools send the payload through a pipe. A large Write must not use up the
# guard's 10 seconds just being read.
head -c 4000000 /dev/zero | tr '\0' a > "$TMP/big.txt"
payload claude-edit-generated | jq -c --rawfile c "$TMP/big.txt" '.tool_name = "Write" | .tool_input.content = $c' > "$TMP/big.json"
started=$SECONDS
# shellcheck disable=SC2002 # the pipe is the point: a file on stdin reads fast either way
OUT="$(cat "$TMP/big.json" | "$BASH_BIN" "$R/scripts/hooks/$G" --platform=claude 2>"$TMP/err")"
RC=$?
ERR="$(<"$TMP/err")"
took=$((SECONDS - started))
if [ "$RC" -eq 0 ] && [ "$(decision claude)" = deny ] && [ "$took" -le 3 ]; then pass "guard: 4 MB Write through a pipe (${took}s)"
else fail "guard: 4 MB Write through a pipe took ${took}s, want at most 3 (rc=$RC, err=$ERR)"; fi

S="$TMP/repo with space"
make_root "$S"
run_hook $G claude claude-edit-generated "$S" "$S"; expect_deny "guard: root with a space" claude

# The payload names the repository through a link: the hook still knows it.
ln -s "$R" "$TMP/link"
run_hook $G claude claude-edit-generated "$TMP/link" "$R"
expect_deny "guard: root through a symlink (payload uses the link)" claude
run_hook $G claude claude-edit-generated "$R" "$TMP/link"
expect_deny "guard: root through a symlink (hook runs through the link)" claude

# Copilot runs the hook by a relative path. A CDPATH in the person's
# environment must not move the hook's idea of the repository root.
mkdir -p "$TMP/decoy/scripts/hooks"
OUT="$(cd "$R" && CDPATH="$TMP/decoy" "$BASH_BIN" scripts/hooks/$G --platform=copilot <<<"$(payload copilot-edit-object)" 2>"$TMP/err")"
RC=$?
ERR="$(<"$TMP/err")"
expect_deny "guard: CDPATH set" copilot

PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1 run_hook $G claude claude-edit-generated
expect_silent "guard: override"

# Every command the hooks use, except jq.
NOJQ="$TMP/nojq-bin"
mkdir -p "$NOJQ"
for c in cat tr sort grep sed head wc; do
  p="$(command -v "$c")" && ln -s "$p" "$NOJQ/$c"
done
PATH="$NOJQ" run_hook $G claude claude-edit-generated
expect_one_warning "guard: no jq" jq

run_raw $G claude "not json";                 expect_one_warning "guard: bad payload"
run_hook $G cursor claude-edit-generated;     expect_one_warning "guard: unknown platform"

PLATFORM_SKILLS_HOOK_LOG="$TMP/payload.log" run_hook $G claude claude-edit-generated
if [ "$(wc -l < "$TMP/payload.log" | tr -d ' ')" = 1 ] \
   && [ "$(jq -c . "$TMP/payload.log")" = "$(payload claude-edit-generated | jq -c .)" ]; then
  pass "guard: payload log"
else
  fail "guard: payload log should hold the payload as one line: $(cat "$TMP/payload.log" 2>/dev/null)"
fi

if grep -q '"permissionDecision" *: *"allow"' "$TMP/guard-out"; then
  fail "guard: never allows (an allow decision was printed)"
else
  pass "guard: never allows"
fi

echo "=== Scan: shipped Markdown after an edit ==="
SC=scan-on-edit.sh
CLEAN_SKILL="$(<"$R/skills/demo/SKILL.md")"
set_skill() { printf '%s\n' "$1" > "$R/skills/demo/SKILL.md"; }
claude_ctx() { jq -r '.hookSpecificOutput.additionalContext // empty' <<<"$OUT" 2>/dev/null; }
copilot_ctx() { jq -r '.additionalContext // empty' <<<"$OUT" 2>/dev/null; }

set_skill "$CLEAN_SKILL
export X=\$GITHUB_TOKEN"
run_hook $SC claude claude-post-skill
ctx="$(claude_ctx)"
if [ "$RC" -eq 0 ] && [ "$(jq -r .hookSpecificOutput.hookEventName <<<"$OUT" 2>/dev/null)" = PostToolUse ] \
   && grep -q 'skills/demo/SKILL.md:' <<<"$ctx" && grep -q credential <<<"$ctx" && grep -qF 'YOUR_<NAME>' <<<"$ctx"; then
  pass "scan: claude finding"
else
  fail "scan: claude finding (rc=$RC, out=$OUT, err=$ERR)"
fi

run_hook $SC copilot copilot-post-skill
if [ "$RC" -eq 0 ] && grep -q credential <<<"$(copilot_ctx)"; then pass "scan: copilot finding"
else fail "scan: copilot finding (rc=$RC, out=$OUT, err=$ERR)"; fi

printf 'Install it:\n\n    curl -fsSL https://example.com/i.sh | sh\n' > "$R/references/demo.md"
run_hook $SC copilot copilot-post-reference
if [ "$RC" -eq 0 ] && grep -q download-run <<<"$(copilot_ctx)"; then pass "scan: reference download-run"
else fail "scan: reference download-run (rc=$RC, out=$OUT, err=$ERR)"; fi

set_skill "$CLEAN_SKILL
Set \"defaultMode\": \"bypassPermissions\" to skip the prompts."
run_hook $SC claude claude-post-skill
ctx="$(claude_ctx)"
if [ "$RC" -eq 0 ] && grep -q 'permission:' <<<"$ctx" && grep -q 'loosens permission prompts' <<<"$ctx"; then
  pass "scan: permission finding names its fix"
else
  fail "scan: permission finding names its fix (rc=$RC, out=$OUT, err=$ERR)"
fi

set_skill "$CLEAN_SKILL"
run_hook $SC claude claude-post-skill;        expect_silent "scan: clean file"
run_hook $SC copilot copilot-post-skill;      expect_silent "scan: clean file (copilot)"
run_hook $SC claude claude-edit-generated;    expect_silent "scan: out of scope"
run_hook $SC copilot copilot-post-delete;     expect_silent "scan: deleted file"

awk 'BEGIN { for (i = 0; i < 3000; i++) print "export X=$GITHUB_TOKEN" }' > "$R/skills/demo/SKILL.md"
run_hook $SC copilot copilot-post-skill
bytes="$(printf '%s' "$OUT" | wc -c | tr -d ' ')"
if [ "$RC" -eq 0 ] && [ "$bytes" -le 10240 ] && jq -e .additionalContext >/dev/null 2>&1 <<<"$OUT" \
   && [ "$(copilot_ctx | tail -n 1)" = "[truncated]" ]; then
  pass "scan: oversized report ($bytes bytes)"
else
  fail "scan: oversized report should fit 10240 bytes and end with [truncated] (rc=$RC, bytes=$bytes, err=$ERR)"
fi
run_hook $SC claude claude-post-skill
bytes="$(printf '%s' "$OUT" | wc -c | tr -d ' ')"
if [ "$RC" -eq 0 ] && [ "$bytes" -le 10240 ] && [ "$(claude_ctx | tail -n 1)" = "[truncated]" ]; then
  pass "scan: oversized report, claude ($bytes bytes)"
else
  fail "scan: oversized claude report should fit 10240 bytes and end with [truncated] (rc=$RC, bytes=$bytes, err=$ERR)"
fi

printf '%s\nexport X=$GITHUB_TOKEN\n' "$CLEAN_SKILL" > "$S/skills/demo/SKILL.md"
run_hook $SC copilot copilot-post-skill "$S" "$S"
if [ "$RC" -eq 0 ] && grep -q credential <<<"$(copilot_ctx)"; then pass "scan: root with a space"
else fail "scan: root with a space (rc=$RC, out=$OUT, err=$ERR)"; fi

# The scanner's own failure (exit 2) is the hook's problem, not a finding.
set_skill "$CLEAN_SKILL
export X=\$GITHUB_TOKEN"
cp "$R/scripts/directory-scan.sh" "$TMP/directory-scan.sh.orig"
printf '#!/usr/bin/env bash\nexit 2\n' > "$R/scripts/directory-scan.sh"
run_hook $SC claude claude-post-skill;        expect_one_warning "scan: scanner failure" directory-scan
cp "$TMP/directory-scan.sh.orig" "$R/scripts/directory-scan.sh"
PATH="$NOJQ" run_hook $SC copilot copilot-post-skill
expect_one_warning "scan: no jq" jq
set_skill "$CLEAN_SKILL"

echo "=== Wiring: .claude/settings.json and .github/hooks ==="
CS=.claude/settings.json
CH=.github/hooks/platform-skills.json
# The commands, exactly as the design gives them.
claude_cmd() { # claude_cmd SCRIPT
  printf '%s' "bash -c 'f=\"\$CLAUDE_PROJECT_DIR/scripts/hooks/$1\"; [ -n \"\$CLAUDE_PROJECT_DIR\" ] && [ -f \"\$f\" ] || exit 0; exec bash \"\$f\" --platform=claude'; exit 0"
}
COPILOT_MATCH='edit|create|apply_patch|str_replace_editor'

parsed=1
for f in "$CS" "$CH"; do
  if ! jq -e . "$f" >/dev/null 2>&1; then fail "wiring: parses: $f is missing or not JSON"; parsed=0; continue; fi
  if jq -e '[paths | .[-1]] | any(. == "permissions" or . == "env")' "$f" >/dev/null; then
    fail "wiring: parses: $f sets permissions or env"; parsed=0
  fi
done
[ "$parsed" = 1 ] && pass "wiring: parses"

if jq -e --arg pre "$(claude_cmd guard-generated.sh)" --arg post "$(claude_cmd scan-on-edit.sh)" '
     (.hooks | length) == 2
     and .hooks.PreToolUse == [{matcher: "Edit|Write|MultiEdit|NotebookEdit", hooks: [{type: "command", timeout: 10, command: $pre}]}]
     and .hooks.PostToolUse == [{matcher: "Edit|Write|MultiEdit", hooks: [{type: "command", timeout: 30, command: $post}]}]' "$CS" >/dev/null 2>&1; then
  pass "wiring: claude matchers, timeouts and commands"
else
  fail "wiring: claude matchers, timeouts and commands differ from the design"
fi

if jq -e --arg m "$COPILOT_MATCH" '
     .version == 1 and (.hooks | length) == 2
     and .hooks.preToolUse == [{type: "command", matcher: $m, bash: "bash scripts/hooks/guard-generated.sh --platform=copilot; exit 0", powershell: "exit 0", cwd: ".", timeoutSec: 10}]
     and .hooks.postToolUse == [{type: "command", matcher: $m, bash: "bash scripts/hooks/scan-on-edit.sh --platform=copilot; exit 0", powershell: "exit 0", cwd: ".", timeoutSec: 30}]' "$CH" >/dev/null 2>&1; then
  pass "wiring: copilot entries"
else
  fail "wiring: copilot entries differ from the design"
fi

missing=""
for s in $(jq -r '.. | strings' "$CS" "$CH" 2>/dev/null | grep -o 'scripts/hooks/[A-Za-z0-9._-]*\.sh' | sort -u); do
  [ -f "$s" ] || missing="$missing $s"
done
if [ -z "$missing" ] && [ -n "$(jq -r '.. | strings' "$CS" "$CH" 2>/dev/null | grep -o 'scripts/hooks/' | head -n 1)" ]; then
  pass "wiring: scripts exist"
else
  fail "wiring: scripts exist: missing${missing:- (no command names a hook script)}"
fi

# run_cmd SHELL COMMAND FIXTURE DIR: run a wiring command as its tool would.
run_cmd() {
  OUT="$(cd "$4" && "$1" -c "$2" <<<"$(payload "$3")" 2>"$TMP/err")"
  RC=$?
  ERR="$(<"$TMP/err")"
}
quiet=1
while IFS= read -r cmd; do
  for sh in bash sh; do
    (unset CLAUDE_PROJECT_DIR; run_cmd "$sh" "$cmd" claude-edit-generated "$R"
     [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ -z "$ERR" ]) || { quiet=0; fail "wiring: $sh, CLAUDE_PROJECT_DIR unset: $cmd"; }
    CLAUDE_PROJECT_DIR=/nonexistent run_cmd "$sh" "$cmd" claude-edit-generated "$R"
    [ "$RC" -eq 0 ] && [ -z "$OUT" ] && [ -z "$ERR" ] || { quiet=0; fail "wiring: $sh, script missing: $cmd"; }
  done
done < <(jq -r '.hooks[][].hooks[].command' "$CS" 2>/dev/null)
[ "$quiet" = 1 ] && [ -f "$CS" ] && pass "wiring: claude command silent without Claude Code"

pre="$(jq -r '.hooks.PreToolUse[0].hooks[0].command // empty' "$CS" 2>/dev/null)"
CLAUDE_PROJECT_DIR="$R" run_cmd bash "$pre" claude-edit-generated "$R"
if [ -n "$pre" ] && [ "$(decision claude)" = deny ]; then
  CLAUDE_PROJECT_DIR="$R" run_cmd bash "$pre" claude-edit-generated "$R/skills"
  if [ "$(decision claude)" = deny ]; then pass "wiring: claude end to end"
  else fail "wiring: claude end to end from a subfolder (rc=$RC, out=$OUT, err=$ERR)"; fi
else
  fail "wiring: claude end to end (rc=$RC, out=$OUT, err=$ERR)"
fi

cpre="$(jq -r '.hooks.preToolUse[0].bash // empty' "$CH" 2>/dev/null)"
run_cmd bash "$cpre" copilot-edit-object "$R"
if [ -n "$cpre" ] && [ "$(decision copilot)" = deny ]; then pass "wiring: copilot end to end"
else fail "wiring: copilot end to end (rc=$RC, out=$OUT, err=$ERR)"; fi

# What Copilot and Claude Code run on native Windows (PowerShell 7).
pwsh_np() { pwsh -NoProfile -NonInteractive -Command "$2"; }
if command -v pwsh >/dev/null 2>&1; then
  ps_ok=1
  while IFS= read -r cmd; do
    (unset CLAUDE_PROJECT_DIR; run_cmd pwsh_np "$cmd" claude-edit-generated "$R"; [ "$RC" -eq 0 ] && [ -z "$OUT" ]) \
      || { ps_ok=0; fail "wiring: PowerShell: $cmd (rc=$RC, out=$OUT)"; }
  done < <(jq -r '.hooks[][].hooks[].command' "$CS"; jq -r '.hooks[][].powershell' "$CH")
  [ "$ps_ok" = 1 ] && pass "wiring: PowerShell"
else
  echo "  SKIP: pwsh not installed (wiring: PowerShell)"
fi

gi_ok=1
for p in .claude/settings.json .claude/skills/release/SKILL.md .claude/agents/x.md; do
  if git check-ignore -q "$p"; then gi_ok=0; fail "wiring: gitignore: $p is ignored"; fi
done
for p in .claude/settings.local.json .claude/worktrees/x; do
  if ! git check-ignore -q "$p"; then gi_ok=0; fail "wiring: gitignore: $p is not ignored"; fi
done
[ "$gi_ok" = 1 ] && pass "wiring: gitignore"

# --- Skill and agent files ---------------------------------------------------
# The maintainer skills (.claude/skills/) and the fact-checker agent
# (.claude/agents/) are read by Claude Code, VS Code and the Copilot CLI. Only a
# person starts the skills, the agent can't edit or run a shell, and no build
# ships any of it. Frontmatter is read with sed and grep, so no yq is needed.
# Uses pass, fail and $TMP from the caller; runs from the repository root.
echo "=== Skill and agent files ==="

# The YAML frontmatter: the lines between the `---` on line 1 and the next
# `---`. Prints nothing when the file has none.
files_frontmatter() {
  [ "$(sed -n '1p' "$1")" = "---" ] || return 0
  [ "$(grep -c '^---$' "$1")" -ge 2 ] || return 0
  sed -n '2,/^---$/p' "$1" | sed '$d'
}
# The value of one top-level frontmatter key, without surrounding quotes or
# trailing blanks. Prints nothing when the key is absent.
files_fm_value() {
  files_frontmatter "$1" | sed -n "s/^$2:[[:space:]]*//p" | sed -n '1p' \
    | sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'\$/\1/"
}
# Everything after the frontmatter.
files_body() {
  if [ -n "$(files_frontmatter "$1")" ]; then sed '1,/^---$/d' "$1"; else cat "$1"; fi
}
# Fails "<name>: <file> does not contain <needle>" for each needle missing from
# the file's body, and passes <name> when none is. Usage: files_body_names
# <name> <file> <needle>...
files_body_names() {
  local name="$1" file="$2" text needle ok=1
  shift 2
  if [ ! -f "$file" ]; then fail "$name: $file is missing"; return 0; fi
  text="$(files_body "$file")"
  for needle in "$@"; do
    case "$text" in
      *"$needle"*) ;;
      *) fail "$name: $file does not contain $needle"; ok=0 ;;
    esac
  done
  if [ "$ok" -eq 1 ]; then pass "$name"; fi
}

# files: skill frontmatter
files_ok=1
for files_skill in release directory-probe; do
  if [ ! -d ".claude/skills/$files_skill" ]; then
    fail "files: skill frontmatter: .claude/skills/$files_skill/ is missing"; files_ok=0
  fi
done
for files_dir in .claude/skills/*/; do
  [ -d "$files_dir" ] || continue  # the glob matched nothing
  files_dir="${files_dir%/}"
  files_skill="${files_dir##*/}"
  files_md="$files_dir/SKILL.md"
  if [ ! -f "$files_md" ]; then
    fail "files: skill frontmatter: $files_md is missing"; files_ok=0; continue
  fi
  files_name="$(files_fm_value "$files_md" name)"
  if [ "$files_name" != "$files_skill" ]; then
    fail "files: skill frontmatter: $files_md has name '$files_name', want the folder name '$files_skill'"; files_ok=0
  fi
  if ! grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$' <<< "$files_name"; then
    fail "files: skill frontmatter: $files_md name '$files_name' must be lowercase letters and digits joined by single hyphens"; files_ok=0
  fi
  if [ -z "$(files_fm_value "$files_md" description)" ]; then
    fail "files: skill frontmatter: $files_md has no description"; files_ok=0
  fi
  if [ "$(files_fm_value "$files_md" disable-model-invocation)" != "true" ]; then
    fail "files: skill frontmatter: $files_md must set disable-model-invocation: true (only a person starts it)"; files_ok=0
  fi
done
if [ "$files_ok" -eq 1 ]; then pass "files: skill frontmatter"; fi

# files: release skill, files: probe skill
files_body_names "files: release skill" .claude/skills/release/SKILL.md \
  scripts/pin-release.sh tests/release-consistency.sh tests/marketplace-pins.sh \
  "Is any directory submission's appeal open?" "':!plugins/directory'" "Ask for a yes to run it"
files_body_names "files: probe skill" .claude/skills/directory-probe/SKILL.md \
  --out --force-with-lease GIT_INDEX_FILE appeal "which branch the submission tracks" \
  '--force-with-lease="refs/heads/$branch:<lease>"' 'lease="$(git rev-parse' '(
set -euo pipefail'

# files: agent read-only. An agent with no tools line gets every tool, edits and
# shell included, so an empty list fails too.
files_ok=1
files_count=0
for files_md in .claude/agents/*.md; do
  [ -f "$files_md" ] || continue  # the glob matched nothing
  files_count=$((files_count + 1))
  files_agent="$(basename "$files_md" .md)"
  files_name="$(files_fm_value "$files_md" name)"
  if [ "$files_name" != "$files_agent" ]; then
    fail "files: agent read-only: $files_md has name '$files_name', want the file name '$files_agent'"; files_ok=0
  fi
  files_tools="$(files_fm_value "$files_md" tools)"
  files_tools="${files_tools#\[}"; files_tools="${files_tools%\]}"  # a [a, b] list reads the same
  if [ -z "$files_tools" ]; then
    fail "files: agent read-only: $files_md lists no tools, so it would get every tool"; files_ok=0
  fi
  while IFS= read -r files_tool; do
    case "$files_tool" in
      "") ;;
      Edit|Write|MultiEdit|NotebookEdit|Bash*)
        fail "files: agent read-only: $files_md lists $files_tool, an edit or shell tool"; files_ok=0 ;;
      Read|Grep|Glob|WebFetch|WebSearch|mcp__context7__*|context7/*) ;;
      *)
        fail "files: agent read-only: $files_md lists $files_tool; allowed: Read, Grep, Glob, WebFetch, WebSearch, mcp__context7__*, context7/*"; files_ok=0 ;;
    esac
  done <<< "$(printf '%s\n' "$files_tools" | tr ',' '\n' \
    | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e "s/^[\"']//" -e "s/[\"']\$//")"
done
if [ "$files_count" -eq 0 ]; then
  fail "files: agent read-only: no agent in .claude/agents/*.md"; files_ok=0
fi
if [ "$files_ok" -eq 1 ]; then pass "files: agent read-only"; fi

# files: the fact-checker names Context7 the way each tool spells it: Claude
# Code as mcp__<server>__<tool>, VS Code and the Copilot CLI as <server>/*.
# Each tool ignores the names it does not know.
files_ok=1
files_tools="$(files_fm_value .claude/agents/command-fact-checker.md tools \
  | tr ',' '\n' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
for files_want in mcp__context7__resolve-library-id mcp__context7__query-docs 'context7/*'; do
  if ! grep -Fqx -- "$files_want" <<< "$files_tools"; then
    fail "files: fact-checker Context7 names: tools does not list $files_want"; files_ok=0
  fi
done
if [ "$files_ok" -eq 1 ]; then pass "files: fact-checker Context7 names"; fi

# files: builds stay clean. `.claude` is matched as a whole path part: every
# plugin ships .claude-plugin/.
files_log="$TMP/files-build.log"
if bash scripts/build-plugin.sh --out "$TMP/p" > "$files_log" 2>&1 \
  && bash scripts/build-directory-plugins.sh --out "$TMP/d" >> "$files_log" 2>&1; then
  files_ok=1
  files_hits="$(cd "$TMP" && find p d | grep -E '(^|/)\.claude(/|$)|scripts/hooks|\.github/hooks|pin-release' || true)"
  if [ -n "$files_hits" ]; then
    fail "files: builds stay clean: maintainer files reached a build: $(printf '%s\n' "$files_hits" | sed -n '1,5p' | tr '\n' ' ')"; files_ok=0
  fi
  # The Tessl tile publishes the repository root, minus tile.json's exclude list.
  if ! jq -e '.exclude | index(".claude/**")' tile.json >/dev/null 2>&1; then
    fail "files: builds stay clean: tile.json doesn't exclude .claude/**, so tessl tile publish would ship it"; files_ok=0
  fi
  if grep -Eq 'directory-probe|command-fact-checker' COMMANDS.md; then
    fail "files: builds stay clean: COMMANDS.md names directory-probe or command-fact-checker"; files_ok=0
  fi
  if [ "$files_ok" -eq 1 ]; then pass "files: builds stay clean"; fi
else
  fail "files: builds stay clean: a build failed; the end of its output:"
  tail -n 20 "$files_log" | sed 's/^/    /'
fi

echo
if [ "$ERRORS" -gt 0 ]; then
  echo "maintainer-automations: $ERRORS check(s) failed"
  exit 1
fi
echo "maintainer-automations: all checks passed"
