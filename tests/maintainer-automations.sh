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
# Payloads are in tests/fixtures/hooks/; __ROOT__ becomes the test root.
# Run from the repository root: bash tests/maintainer-automations.sh
set -uo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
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
   && jq -r .hookSpecificOutput.permissionDecisionReason <<<"$OUT" | grep -q 'scripts/build-directory-plugins.sh' \
   && jq -r .hookSpecificOutput.permissionDecisionReason <<<"$OUT" | grep -q 'through the shell'; then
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

S="$TMP/repo with space"
make_root "$S"
run_hook $G claude claude-edit-generated "$S" "$S"; expect_deny "guard: root with a space" claude

# The payload names the repository through a link: the hook still knows it.
ln -s "$R" "$TMP/link"
run_hook $G claude claude-edit-generated "$TMP/link" "$R"
expect_deny "guard: root through a symlink (payload uses the link)" claude
run_hook $G claude claude-edit-generated "$R" "$TMP/link"
expect_deny "guard: root through a symlink (hook runs through the link)" claude

PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1 run_hook $G claude claude-edit-generated
expect_silent "guard: override"

# Every command the hooks use, except jq.
NOJQ="$TMP/nojq-bin"
mkdir -p "$NOJQ"
for c in tr sort grep sed head wc; do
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

# --- wiring section (Task 3) ---

# --- files section (Task 5) ---

echo
if [ "$ERRORS" -gt 0 ]; then
  echo "maintainer-automations: $ERRORS check(s) failed"
  exit 1
fi
echo "maintainer-automations: all checks passed"
