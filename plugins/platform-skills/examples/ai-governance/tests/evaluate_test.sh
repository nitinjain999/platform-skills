#!/usr/bin/env bash
# Several tests set policy globals (PROTECTED_PATHS, DENIED_COMMANDS,
# MAX_DIFF_FILES, REQUIRE_DISCLOSURE, POLICY_FILE) that are read by the
# functions sourced from evaluate.sh. shellcheck cannot see through the
# dynamic `source` below, so it reports them as unused.
# shellcheck disable=SC2034
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EVAL="$SCRIPT_DIR/evaluate.sh"
PASS=0
FAIL=0

assert_eq() {
  local desc="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    PASS=$((PASS+1))
  else
    FAIL=$((FAIL+1))
    echo "FAIL: $desc"
    echo "  expected: $expected"
    echo "  actual:   $actual"
  fi
}

# shellcheck source=../evaluate.sh
source "$EVAL" --source-only

# Fail loudly here, once, with a clear message — rather than letting the
# suite die silently and unexplained inside test_load_policy_valid, whose
# unsubshelled `load_policy` call needs yq's exit-2 path to stay reserved
# for the dedicated missing-yq test, not for an environment that's simply
# missing the dependency every other test in this file already assumes.
if ! command -v yq >/dev/null 2>&1; then
  echo "FATAL: yq is required to run this test suite (see references/ai-governance.md)." >&2
  exit 1
fi

test_copilot_deny_envelope() {
  PLATFORM="copilot"
  local out
  out="$(emit_decision "deny" "test reason" 2>/dev/null)"
  assert_eq "copilot deny envelope" \
    '{"permissionDecision":"deny","permissionDecisionReason":"test reason"}' \
    "$out"
}

test_copilot_deny_envelope

test_claude_deny_envelope() {
  PLATFORM="claude"
  local out
  out="$(emit_decision "deny" "test reason" 2>/dev/null)"
  assert_eq "claude deny envelope" \
    '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"test reason"}}' \
    "$out"
}

test_claude_deny_envelope

# A pass prints nothing and exits 0. An explicit allow decision would skip the
# user's own permission prompt for the call; silence leaves the call to the
# normal permission rules.
test_copilot_allow_prints_nothing() {
  PLATFORM="copilot"
  local out exit_code
  out="$(emit_decision "allow" 2>/dev/null)"
  exit_code=$?
  assert_eq "copilot allow prints nothing" "" "$out"
  assert_eq "copilot allow exit code" "0" "$exit_code"
}

test_copilot_allow_prints_nothing

test_claude_allow_prints_nothing() {
  PLATFORM="claude"
  local out exit_code
  out="$(emit_decision "allow" 2>/dev/null)"
  exit_code=$?
  assert_eq "claude allow prints nothing" "" "$out"
  assert_eq "claude allow exit code" "0" "$exit_code"
}

test_claude_allow_prints_nothing

test_ci_allow_prints_nothing() {
  # --mode=ci with no --platform is what the merge-time workflow runs. The
  # workflow reads the exit code and the audit log, never stdout.
  local saved_mode="$MODE"
  MODE="ci"; PLATFORM=""
  local out exit_code
  out="$(emit_decision "allow" 2>/dev/null)"
  exit_code=$?
  MODE="$saved_mode"; PLATFORM="copilot"
  assert_eq "ci allow prints nothing" "" "$out"
  assert_eq "ci allow exit code" "0" "$exit_code"
}

test_ci_allow_prints_nothing

test_evaluator_has_no_explicit_allow() {
  # Regression guard: the same pattern scripts/directory-scan.sh flags.
  assert_eq "evaluate.sh carries no explicit allow decision" "0" \
    "$(grep -cE 'permissionDecision"?[[:space:]]*:[[:space:]]*"allow"' "$EVAL" || true)"
}

test_evaluator_has_no_explicit_allow

test_deny_exit_codes() {
  # Verify deny always exits with code 2
  PLATFORM="copilot"
  local out exit_code
  out="$(emit_decision "deny" "reason" 2>/dev/null)"
  exit_code=$?
  assert_eq "copilot deny exit code" "2" "$exit_code"

  PLATFORM="claude"
  out="$(emit_decision "deny" "reason" 2>/dev/null)"
  exit_code=$?
  assert_eq "claude deny exit code" "2" "$exit_code"
}

test_deny_exit_codes

test_unknown_platform_exit_code() {
  PLATFORM="unknown"
  local out exit_code
  out="$(emit_decision "allow" 2>/dev/null)"
  exit_code=$?
  assert_eq "unknown platform exit code" "1" "$exit_code"
}

test_unknown_platform_exit_code

test_neutral_platform_envelope() {
  # --platform=none is the dry-run renderer behind `check` mode: no vendor
  # envelope, and the short rule code is carried in its own field.
  local saved_platform="$PLATFORM"
  PLATFORM="none"
  local out rc
  out="$(emit_decision "deny" "protected_paths: secrets/** (secrets/x.yaml)" "protected_paths" 2>/dev/null)"
  rc=$?
  assert_eq "neutral deny shape" \
    '{"decision":"deny","rule":"protected_paths","reason":"protected_paths: secrets/** (secrets/x.yaml)"}' \
    "$out"
  assert_eq "neutral deny exit code" "2" "$rc"

  out="$(emit_decision "allow" 2>/dev/null)"
  rc=$?
  assert_eq "neutral allow shape" '{"decision":"allow"}' "$out"
  assert_eq "neutral allow exit code" "0" "$rc"
  PLATFORM="$saved_platform"
}

test_neutral_platform_envelope

test_json_string_escapes() {
  # Newline escape
  local out
  out="$(json_string $'hello\nworld')"
  assert_eq "json_string newline escape" \
    '"hello\nworld"' \
    "$out"

  # Tab escape
  out="$(json_string $'hello\tworld')"
  assert_eq "json_string tab escape" \
    '"hello\tworld"' \
    "$out"

  # Carriage return escape
  out="$(json_string $'hello\rworld')"
  assert_eq "json_string carriage return escape" \
    '"hello\rworld"' \
    "$out"

  # Combined with quote and backslash (literal backslash in input)
  out="$(json_string $'a\nb"c\\d')"
  assert_eq "json_string combined escapes" \
    '"a\nb\"c\\d"' \
    "$out"
}

test_json_string_escapes

test_load_policy_missing_yq() {
  PLATFORM="copilot"
  local tmp
  tmp="$(mktemp -d)"
  cat > "$tmp/policy.yaml" << 'YAML'
version: 1
source: local
enforcement: block
protected_paths:
  - "secrets/**"
denied_commands:
  - "rm -rf"
max_diff_files: 25
require_disclosure: true
YAML
  POLICY_FILE="$tmp/policy.yaml"
  local out rc
  out="$(PATH="" load_policy 2>/dev/null)"
  rc=$?
  assert_eq "missing yq denies, exit 2" "2" "$rc"
  assert_eq "missing yq reason specific" "true" \
    "$(grep -q "yq not installed" <<< "$out" && echo true || echo false)"
  rm -rf "$tmp"
}

test_load_policy_valid() {
  PLATFORM="copilot"
  local tmp
  tmp="$(mktemp -d)"
  cat > "$tmp/policy.yaml" << 'YAML'
version: 1
source: local
enforcement: block
protected_paths:
  - "secrets/**"
denied_commands:
  - "rm -rf"
max_diff_files: 25
require_disclosure: true
YAML
  POLICY_FILE="$tmp/policy.yaml"
  load_policy
  assert_eq "valid policy loads enforcement=block" "block" "$ENFORCEMENT"
  rm -rf "$tmp"
}

test_load_policy_rejects_scalar_protected_paths() {
  # protected_paths as a scalar is syntactically valid YAML. Without the type
  # check, `.protected_paths[]` errors, `|| true` swallows it, and
  # PROTECTED_PATHS silently ends up empty — matching nothing instead of
  # failing closed. This must deny at load time, not degrade to "no rules".
  PLATFORM="copilot"
  local tmp
  tmp="$(mktemp -d)"
  cat > "$tmp/policy.yaml" << 'YAML'
version: 1
source: local
enforcement: block
protected_paths: "secrets/**"
denied_commands: []
max_diff_files: 25
require_disclosure: false
YAML
  POLICY_FILE="$tmp/policy.yaml"
  local out rc
  out="$(load_policy 2>/dev/null)"
  rc=$?
  assert_eq "scalar protected_paths denies, exit 2" "2" "$rc"
  assert_eq "scalar protected_paths reason specific" "true" \
    "$(grep -q "policy_load_failed: .protected_paths must be a list" <<< "$out" && echo true || echo false)"
  rm -rf "$tmp"
}

test_load_policy_rejects_scalar_protected_paths

test_load_policy_missing_yq
test_load_policy_valid

test_match_protected_path_hit() {
  PROTECTED_PATHS=(".github/workflows/**" ".ai-governance.yaml" ".ai-governance/**")
  local matched
  matched="$(match_protected_path ".github/workflows/release.yml")"
  assert_eq "workflows glob matches" ".github/workflows/**" "$matched"
}

test_match_protected_path_governance_asset() {
  PROTECTED_PATHS=(".ai-governance.yaml" ".ai-governance/**")
  local matched
  matched="$(match_protected_path ".ai-governance/evaluate.sh")"
  assert_eq "governance asset glob matches" ".ai-governance/**" "$matched"
}

test_match_protected_path_miss() {
  PROTECTED_PATHS=(".github/workflows/**")
  if match_protected_path "src/app.py" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: unrelated path should not match"
  else
    PASS=$((PASS+1))
  fi
}

test_match_protected_path_nested() {
  PROTECTED_PATHS=(".ai-governance/**")
  local matched
  matched="$(match_protected_path ".ai-governance/policies/nested/deep/file.yaml")"
  assert_eq "recursive glob matches multiple path segments" ".ai-governance/**" "$matched"
}

test_match_protected_path_leading_double_star_root() {
  # `**/secrets/**` as a case pattern is `*/secrets/*` — it demands a literal
  # `/` before "secrets", so a root-level `secrets/token.yaml` (no parent
  # directory) does not match on its own, even though the shipped default
  # policy pack uses exactly this pattern to mean "at any depth including
  # root". Both the root and nested cases must match the same stored pattern.
  PROTECTED_PATHS=("**/secrets/**" "**/*.tfstate")
  local matched
  matched="$(match_protected_path "secrets/token.yaml")"
  assert_eq "root-level secrets/ matches **/secrets/**" "**/secrets/**" "$matched"
  matched="$(match_protected_path "a/secrets/token.yaml")"
  assert_eq "nested secrets/ still matches **/secrets/**" "**/secrets/**" "$matched"
  matched="$(match_protected_path "terraform.tfstate")"
  assert_eq "root-level .tfstate matches **/*.tfstate" "**/*.tfstate" "$matched"
}

test_match_protected_path_leading_double_star_root

test_match_protected_path_hit
test_match_protected_path_governance_asset
test_match_protected_path_miss
test_match_protected_path_nested

test_match_protected_path_empty_array() {
  PROTECTED_PATHS=()
  if match_protected_path "src/app.py" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: empty PROTECTED_PATHS should not match"
  else
    PASS=$((PASS+1))
  fi
}

test_match_protected_path_empty_array

test_match_governance_asset_hits() {
  # GOVERNANCE_ASSETS is hardcoded, not policy-driven, so it cannot be weakened
  # by editing the policy file it protects.
  assert_eq "governance asset: policy file" ".ai-governance.yaml" \
    "$(match_governance_asset ".ai-governance.yaml")"
  assert_eq "governance asset: evaluator" ".ai-governance/**" \
    "$(match_governance_asset ".ai-governance/evaluate.sh")"
  assert_eq "governance asset: copilot hook" ".github/hooks/**" \
    "$(match_governance_asset ".github/hooks/preToolUse.json")"
  assert_eq "governance asset: merge-time check" ".github/workflows/ai-governance-check.yml" \
    "$(match_governance_asset ".github/workflows/ai-governance-check.yml")"
  assert_eq "governance asset: claude settings" ".claude/settings.json" \
    "$(match_governance_asset ".claude/settings.json")"
}

test_match_governance_asset_miss() {
  if match_governance_asset ".github/workflows/release.yml" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: an ordinary workflow is not a governance asset"
  else
    PASS=$((PASS+1))
  fi
}

test_match_governance_asset_hits
test_match_governance_asset_miss

test_match_denied_command_hit() {
  DENIED_COMMANDS=("terraform apply" "rm -rf")
  local matched
  matched="$(match_denied_command "terraform apply -auto-approve")"
  assert_eq "terraform apply prefix matches" "terraform apply" "$matched"
}

test_match_denied_command_different_flag_position() {
  DENIED_COMMANDS=("terraform apply")
  if match_denied_command "terraform -chdir=x apply" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: terraform -chdir=x apply must NOT match (documented non-coverage)"
  else
    PASS=$((PASS+1))
  fi
}

test_match_denied_command_split_flags_bypass() {
  DENIED_COMMANDS=("rm -rf")
  if match_denied_command "rm -r -f" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: rm -r -f must NOT match rm -rf (documented non-coverage — different tokens)"
  else
    PASS=$((PASS+1))
  fi
}

test_match_denied_command_wrapper_name_bypass() {
  DENIED_COMMANDS=("terraform apply")
  if match_denied_command "terraform_apply_wrapper" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: terraform_apply_wrapper must NOT match (different token entirely)"
  else
    PASS=$((PASS+1))
  fi
}

test_match_denied_command_hit
test_match_denied_command_different_flag_position
test_match_denied_command_split_flags_bypass
test_match_denied_command_wrapper_name_bypass

test_match_denied_command_empty_array() {
  DENIED_COMMANDS=()
  if match_denied_command "rm -rf" >/dev/null; then
    FAIL=$((FAIL+1)); echo "FAIL: empty DENIED_COMMANDS should not match"
  else
    PASS=$((PASS+1))
  fi
}

test_match_denied_command_empty_array

test_reason_string() {
  assert_eq "reason_string joins code and detail" "protected_paths: secrets/**" \
    "$(reason_string "protected_paths" "secrets/**")"
  assert_eq "reason_string omits an empty detail" "policy_load_failed" \
    "$(reason_string "policy_load_failed" "")"
}

test_tier_outcome_mapping() {
  local saved="$ENFORCEMENT"
  ENFORCEMENT="block"
  assert_eq "tier block -> deny" "deny" "$(tier_outcome)"
  ENFORCEMENT="warn"
  assert_eq "tier warn -> would_deny_warn (distinct from audit)" "would_deny_warn" "$(tier_outcome)"
  ENFORCEMENT="audit"
  assert_eq "tier audit -> would_deny" "would_deny" "$(tier_outcome)"
  ENFORCEMENT="not-a-tier"
  assert_eq "unrecognized tier falls back to audit behavior" "would_deny" "$(tier_outcome)"
  ENFORCEMENT="audit"
  assert_eq "force_deny overrides the audit tier" "deny" "$(tier_outcome "self_disable")"
  ENFORCEMENT="$saved"
}

test_is_write_intent() {
  # Read-only tool names never carry write intent.
  if is_write_intent "Read" "false"; then
    FAIL=$((FAIL+1)); echo "FAIL: Read must not be write intent"
  else PASS=$((PASS+1)); fi
  if is_write_intent "grep" "false"; then
    FAIL=$((FAIL+1)); echo "FAIL: grep must not be write intent"
  else PASS=$((PASS+1)); fi
  # Known write tools do.
  if is_write_intent "Edit" "false"; then PASS=$((PASS+1));
  else FAIL=$((FAIL+1)); echo "FAIL: Edit must be write intent"; fi
  if is_write_intent "Write" "false"; then PASS=$((PASS+1));
  else FAIL=$((FAIL+1)); echo "FAIL: Write must be write intent"; fi
  # An edit payload wins over the tool name (fail-closed).
  if is_write_intent "Read" "true"; then PASS=$((PASS+1));
  else FAIL=$((FAIL+1)); echo "FAIL: an edit payload is write intent whatever the tool is called"; fi
  # An unknown tool name fails closed.
  if is_write_intent "SomeFutureTool" "false"; then PASS=$((PASS+1));
  else FAIL=$((FAIL+1)); echo "FAIL: unknown tool names must fail closed to write intent"; fi
}

test_is_post_event_casing() {
  local saved="$EVENT"
  EVENT="postToolUse"
  if is_post_event; then PASS=$((PASS+1));
  else FAIL=$((FAIL+1)); echo "FAIL: postToolUse (Copilot casing) must be a post event"; fi
  EVENT="PostToolUse"
  if is_post_event; then PASS=$((PASS+1));
  else FAIL=$((FAIL+1)); echo "FAIL: PostToolUse (Claude casing) must be a post event"; fi
  EVENT="preToolUse"
  if is_post_event; then FAIL=$((FAIL+1)); echo "FAIL: preToolUse must not be a post event";
  else PASS=$((PASS+1)); fi
  EVENT=""
  if is_post_event; then FAIL=$((FAIL+1)); echo "FAIL: an unset event must not be a post event";
  else PASS=$((PASS+1)); fi
  EVENT="$saved"
}

test_reason_string
test_tier_outcome_mapping
test_is_write_intent
test_is_post_event_casing

test_decide_block_tier_denies() {
  ENFORCEMENT="block"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"
  cd "$tmp" || return 1
  local out rc
  out="$(decide "true" "protected_paths" "secrets/** (secrets/config.yaml)" "secrets/config.yaml" 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1
  assert_eq "block tier: exit 2" "2" "$rc"
  assert_eq "block tier: deny envelope" \
    '{"permissionDecision":"deny","permissionDecisionReason":"protected_paths: secrets/** (secrets/config.yaml)"}' \
    "$out"
  rm -rf "$tmp"
}

test_decide_audit_tier_allows_and_logs() {
  ENFORCEMENT="audit"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"
  cd "$tmp" || return 1
  local out rc
  out="$(decide "true" "protected_paths" "secrets/** (secrets/config.yaml)" "secrets/config.yaml" 2>/dev/null)"
  rc=$?
  local logged outcome_field rule_field
  logged="$(grep -c "would_deny" .ai-governance/audit.log 2>/dev/null || true)"
  outcome_field="$(awk -F'\t' 'NR==1{print $3}' .ai-governance/audit.log 2>/dev/null)"
  rule_field="$(awk -F'\t' 'NR==1{print $4}' .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1
  assert_eq "audit tier: a would-deny prints nothing" "" "$out"
  assert_eq "audit tier: exit 0" "0" "$rc"
  assert_eq "audit tier: would_deny logged" "1" "$logged"
  assert_eq "audit tier: outcome field is exactly would_deny" "would_deny" "$outcome_field"
  assert_eq "audit tier: rule field is a short stable code" "protected_paths" "$rule_field"
  rm -rf "$tmp"
}

test_decide_force_deny_overrides_tier() {
  # The self-disable guarantee: deny regardless of tier, even under audit.
  ENFORCEMENT="audit"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"
  cd "$tmp" || return 1
  local out rc outcome_field
  out="$(decide "true" "self_disable" ".ai-governance.yaml changed alongside iam/policy.json" \
    ".ai-governance.yaml" "self_disable" 2>/dev/null)"
  rc=$?
  outcome_field="$(awk -F'\t' 'NR==1{print $3}' .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1
  assert_eq "force_deny under audit tier: exit 2" "2" "$rc"
  assert_eq "force_deny under audit tier: real deny logged" "deny" "$outcome_field"
  assert_eq "force_deny under audit tier: deny envelope" "true" \
    "$(grep -q '"permissionDecision":"deny"' <<< "$out" && echo true || echo false)"
  rm -rf "$tmp"
}

test_decide_block_tier_denies
test_decide_audit_tier_allows_and_logs
test_decide_force_deny_overrides_tier

test_hook_mode_copilot_camelcase_edit_deny() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out
  out="$(echo '{"toolName":"edit","toolArgs":{"path":".github/workflows/release.yml"}}' | run_hook_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "copilot camelCase edit denied" \
    '{"permissionDecision":"deny","permissionDecisionReason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}' \
    "$out"
}

test_hook_mode_claude_bash_deny() {
  ENFORCEMENT="block"
  DENIED_COMMANDS=("rm -rf")
  PLATFORM="claude"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out
  out="$(echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/x"}}' | run_hook_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "claude bash denied" \
    '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"denied_commands: rm -rf"}}' \
    "$out"
}

test_hook_mode_allow_when_no_match() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=()
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(echo '{"toolName":"edit","toolArgs":{"path":"src/app.py"}}' | run_hook_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "unrelated edit passes silently" "" "$out"
  assert_eq "unrelated edit exits 0" "0" "$rc"
}

test_hook_mode_no_path_no_command() {
  PLATFORM="copilot"
  local out rc
  out="$(echo '{"toolName":"read"}' | run_hook_mode 2>/dev/null)"
  rc=$?
  assert_eq "no path/command passes silently" "" "$out"
  assert_eq "no path/command exits 0" "0" "$rc"
}

test_source_only_suppresses_main_with_other_flags() {
  local out
  out="$(echo '{"toolName":"edit","toolArgs":{"path":".github/workflows/x.yml"}}' | \
    bash "$EVAL" --source-only --mode=hook --platform=copilot 2>/dev/null)"
  assert_eq "source-only suppresses main even with mode/platform present" "" "$out"
}

test_hook_mode_read_of_protected_path_allows() {
  # protected_paths gates writes, not reads. Denying a Read makes `block` tier
  # unusable in practice, and the predictable response is to remove the hook.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=()
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log_written
  out="$(echo '{"toolName":"read","toolArgs":{"path":".github/workflows/release.yml"}}' | run_hook_mode 2>/dev/null)"
  rc=$?
  log_written="$([[ -e .ai-governance/audit.log ]] && echo true || echo false)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "copilot read of a protected path passes silently under block tier" "" "$out"
  assert_eq "copilot read of a protected path exits 0" "0" "$rc"
  assert_eq "an allowed read writes no audit line" "false" "$log_written"
}

test_hook_mode_claude_read_tool_allows() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=()
  PLATFORM="claude"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(echo '{"tool_name":"Read","tool_input":{"file_path":".github/workflows/release.yml"}}' | run_hook_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "claude Read of a protected path passes silently under block tier" "" "$out"
  assert_eq "claude Read of a protected path exits 0" "0" "$rc"
}

test_hook_mode_write_of_protected_path_denies() {
  # Same path, same tier, write intent -> still denied.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=()
  PLATFORM="claude"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out
  out="$(echo '{"tool_name":"Write","tool_input":{"file_path":".github/workflows/release.yml","content":"x"}}' | run_hook_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "claude Write of the same protected path is denied" \
    '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}}' \
    "$out"
}

test_hook_mode_edit_payload_beats_unknown_tool_name() {
  # new_string/old_string present -> write intent even for an unrecognized tool.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=()
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out
  out="$(echo '{"tool_name":"SomeFuturePatcher","tool_input":{"file_path":".github/workflows/release.yml","old_string":"a","new_string":"b"}}' | run_hook_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "an edit payload is denied regardless of tool name" \
    '{"permissionDecision":"deny","permissionDecisionReason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}' \
    "$out"
}

test_hook_mode_denied_command_unaffected_by_write_intent_gate() {
  # denied_commands is gated on `command`, not on the write-intent check, so a
  # tool named "read" that is actually running a shell command is still caught.
  ENFORCEMENT="block"
  PROTECTED_PATHS=()
  DENIED_COMMANDS=("rm -rf")
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out
  out="$(echo '{"toolName":"read","toolArgs":{"command":"rm -rf /tmp/x"}}' | run_hook_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "denied_commands still fires for a read-named command tool" \
    '{"permissionDecision":"deny","permissionDecisionReason":"denied_commands: rm -rf"}' \
    "$out"
}

test_post_event_logs_completion_only() {
  # postToolUse must not re-run the decision logic — that would duplicate the
  # audit line preToolUse already wrote for the same call.
  ENFORCEMENT="audit"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=("rm -rf")
  PLATFORM="claude"
  local saved_event="$EVENT" saved_mode="$MODE"
  EVENT="PostToolUse"; MODE="hook"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log
  out="$(echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf /tmp/x"}}' | run_post_hook_mode 2>/dev/null)"
  rc=$?
  log="$(cat .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  EVENT="$saved_event"; MODE="$saved_mode"
  assert_eq "post event emits no decision body" "" "$out"
  assert_eq "post event exits 0" "0" "$rc"
  assert_eq "post event logs exactly one line" "1" "$(printf '%s\n' "$log" | grep -c . || true)"
  assert_eq "post event outcome field is completed" "completed" \
    "$(printf '%s\n' "$log" | awk -F'\t' 'NR==1{print $3}')"
  assert_eq "post event rule field is post_tool_use" "post_tool_use" \
    "$(printf '%s\n' "$log" | awk -F'\t' 'NR==1{print $4}')"
  assert_eq "post event does not re-evaluate rules" "false" \
    "$(grep -q "would_deny" <<< "$log" && echo true || echo false)"
}

test_check_mode_hook_writes_no_audit_log() {
  # `check` mode (--platform=none) renders a neutral decision and must leave
  # the real audit trail untouched.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  DENIED_COMMANDS=()
  local saved_mode="$MODE"
  PLATFORM="none"; MODE="hook"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log_written
  out="$(echo '{"toolName":"edit","toolArgs":{"path":".github/workflows/release.yml"}}' | run_hook_mode 2>/dev/null)"
  rc=$?
  log_written="$([[ -e .ai-governance/audit.log ]] && echo true || echo false)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  PLATFORM="copilot"; MODE="$saved_mode"
  assert_eq "check mode renders a neutral decision" \
    '{"decision":"deny","rule":"protected_paths","reason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}' \
    "$out"
  assert_eq "check mode deny exits 2" "2" "$rc"
  assert_eq "check mode writes no audit log" "false" "$log_written"
}

test_hook_mode_copilot_camelcase_edit_deny
test_hook_mode_claude_bash_deny
test_hook_mode_allow_when_no_match
test_hook_mode_no_path_no_command
test_hook_mode_read_of_protected_path_allows
test_hook_mode_claude_read_tool_allows
test_hook_mode_write_of_protected_path_denies
test_hook_mode_edit_payload_beats_unknown_tool_name
test_hook_mode_denied_command_unaffected_by_write_intent_gate
test_post_event_logs_completion_only
test_check_mode_hook_writes_no_audit_log
test_source_only_suppresses_main_with_other_flags

# Every ci-mode test runs from a scratch cwd: AUDIT_LOG is a relative path, so
# running these in the repo root would leave a real .ai-governance/audit.log
# behind — and this suite is a CI gate (tests/handbook-consistency.sh).
test_ci_mode_protected_path_denies() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=0
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(printf '%s\0' ".github/workflows/release.yml" "src/app.py" | run_ci_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "ci mode protected path: exit 2" "2" "$rc"
  assert_eq "ci mode protected path: deny reason" "true" \
    "$(grep -q "protected_paths" <<< "$out" && echo true || echo false)"
}

test_ci_mode_max_diff_files() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=()
  MAX_DIFF_FILES=2
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(printf '%s\0' "a.txt" "b.txt" "c.txt" | run_ci_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "ci mode max_diff_files: exit 2" "2" "$rc"
  assert_eq "ci mode max_diff_files: reason" "true" \
    "$(grep -q "max_diff_files" <<< "$out" && echo true || echo false)"
}

test_ci_mode_allow_when_clean() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=25
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(printf '%s\0' "src/app.py" | run_ci_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "ci mode passes silently when nothing matches" "" "$out"
  assert_eq "ci mode exits 0 when nothing matches" "0" "$rc"
}

test_ci_mode_protected_path_denies
test_ci_mode_max_diff_files
test_ci_mode_allow_when_clean

test_ci_mode_aggregate_not_per_file() {
  # A single invocation with 3 files and max_diff_files=2 must deny on the
  # aggregate count even though ci_mode is called exactly once, not 3 times.
  ENFORCEMENT="block"
  PROTECTED_PATHS=()
  MAX_DIFF_FILES=2
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out
  out="$(printf '%s\0%s\0%s\0' "a.txt" "b.txt" "c.txt" | run_ci_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "aggregate max_diff_files fires from one invocation" "true" \
    "$(grep -q "max_diff_files: 3 > 2" <<< "$out" && echo true || echo false)"
}

test_ci_mode_aggregate_not_per_file

test_ci_mode_reports_every_violation() {
  # The regression this pins: decide() always exits, so calling it inside the
  # per-file loop stopped at the first protected-path hit and never evaluated
  # max_diff_files or require_disclosure at all.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=2
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log
  out="$(printf '%s\0' ".github/workflows/a.yml" ".github/workflows/b.yml" "src/app.py" \
    | run_ci_mode 2>/dev/null)"
  rc=$?
  log="$(cat .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "multi-violation: exit 2" "2" "$rc"
  assert_eq "multi-violation: first protected path reported" "true" \
    "$(grep -q "a.yml" <<< "$out" && echo true || echo false)"
  assert_eq "multi-violation: second protected path also reported" "true" \
    "$(grep -q "b.yml" <<< "$out" && echo true || echo false)"
  assert_eq "multi-violation: max_diff_files evaluated despite earlier hits" "true" \
    "$(grep -q "max_diff_files: 3 > 2" <<< "$out" && echo true || echo false)"
  assert_eq "multi-violation: one audit line per violation" "3" \
    "$(printf '%s\n' "$log" | grep -c . || true)"
}

test_ci_mode_reports_every_violation

test_ci_mode_self_disable_denies_under_audit() {
  # Spec guarantee: a governance asset changed alongside another protected path
  # denies regardless of tier, so a team onboarding under `audit` cannot have
  # its own governance config quietly switched off.
  ENFORCEMENT="audit"
  PROTECTED_PATHS=(".github/workflows/**" ".ai-governance.yaml")
  MAX_DIFF_FILES=0
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log
  out="$(printf '%s\0' ".ai-governance.yaml" ".github/workflows/release.yml" | run_ci_mode 2>/dev/null)"
  rc=$?
  log="$(cat .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "self-disable under audit tier: exit 2" "2" "$rc"
  assert_eq "self-disable under audit tier: self_disable in reason" "true" \
    "$(grep -q "self_disable" <<< "$out" && echo true || echo false)"
  assert_eq "self-disable under audit tier: logs a real deny, never would_deny" "false" \
    "$(grep -q "would_deny" <<< "$log" && echo true || echo false)"
}

test_ci_mode_governance_asset_alone_follows_tier() {
  # A governance asset on its own is an ordinary protected_paths hit and still
  # obeys the tier — only the combination triggers the override.
  ENFORCEMENT="audit"
  PROTECTED_PATHS=(".ai-governance.yaml")
  MAX_DIFF_FILES=0
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log
  out="$(printf '%s\0' ".ai-governance.yaml" | run_ci_mode 2>/dev/null)"
  rc=$?
  log="$(cat .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "governance asset alone under audit passes silently" "" "$out"
  assert_eq "governance asset alone under audit exits 0" "0" "$rc"
  assert_eq "governance asset alone logs would_deny" "would_deny" \
    "$(printf '%s\n' "$log" | awk -F'\t' 'NR==1{print $3}')"
  assert_eq "governance asset alone does not fire self_disable" "false" \
    "$(grep -q "self_disable" <<< "$log" && echo true || echo false)"
}

test_ci_mode_self_disable_denies_under_audit
test_ci_mode_governance_asset_alone_follows_tier

test_ci_mode_warn_tier_is_distinct_from_audit() {
  # warn must be distinguishable in the log so the CI workflow knows to post a
  # PR comment; audit stays silent.
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=0
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local warn_out warn_rc warn_field audit_field
  ENFORCEMENT="warn"
  warn_out="$(printf '%s\0' ".github/workflows/release.yml" | run_ci_mode 2>/dev/null)"
  warn_rc=$?
  warn_field="$(awk -F'\t' 'NR==1{print $3}' .ai-governance/audit.log 2>/dev/null)"
  rm -rf .ai-governance
  ENFORCEMENT="audit"
  printf '%s\0' ".github/workflows/release.yml" | run_ci_mode >/dev/null 2>&1
  audit_field="$(awk -F'\t' 'NR==1{print $3}' .ai-governance/audit.log 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "warn tier lets the PR through silently" "" "$warn_out"
  assert_eq "warn tier exits 0" "0" "$warn_rc"
  assert_eq "warn tier outcome is would_deny_warn" "would_deny_warn" "$warn_field"
  assert_eq "audit tier outcome is would_deny" "would_deny" "$audit_field"
}

test_ci_mode_warn_tier_is_distinct_from_audit

test_ci_mode_dry_run_writes_no_audit_log() {
  # `check --diff` uses --mode=ci --platform=none: neutral output, no audit line.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=0
  REQUIRE_DISCLOSURE="false"
  local saved_mode="$MODE"
  PLATFORM="none"; MODE="ci"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc log_written
  out="$(printf '%s\0' ".github/workflows/release.yml" | run_ci_mode 2>/dev/null)"
  rc=$?
  log_written="$([[ -e .ai-governance/audit.log ]] && echo true || echo false)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  PLATFORM="copilot"; MODE="$saved_mode"
  assert_eq "ci dry run renders a neutral decision" \
    '{"decision":"deny","rule":"protected_paths","reason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}' \
    "$out"
  assert_eq "ci dry run deny exits 2" "2" "$rc"
  assert_eq "ci dry run writes no audit log" "false" "$log_written"
}

test_ci_mode_dry_run_multiple_rule_codes() {
  # The neutral `rule` field carries every distinct code that fired, deduped.
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=2
  REQUIRE_DISCLOSURE="false"
  local saved_mode="$MODE"
  PLATFORM="none"; MODE="ci"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rule
  out="$(printf '%s\0' ".github/workflows/a.yml" ".github/workflows/b.yml" "src/app.py" \
    | run_ci_mode 2>/dev/null)"
  cd - >/dev/null || return 1; rm -rf "$tmp"
  PLATFORM="copilot"; MODE="$saved_mode"
  rule="$(printf '%s' "$out" | sed -n 's/.*"rule":"\([^"]*\)".*/\1/p')"
  assert_eq "neutral rule field dedupes and joins codes" "protected_paths,max_diff_files" "$rule"
}

test_ci_mode_dry_run_writes_no_audit_log
test_ci_mode_dry_run_multiple_rule_codes

test_ci_mode_empty_stdin() {
  ENFORCEMENT="block"
  PROTECTED_PATHS=(".github/workflows/**")
  MAX_DIFF_FILES=25
  REQUIRE_DISCLOSURE="false"
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(printf "" | run_ci_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  assert_eq "ci mode passes silently on empty stdin (no changed files)" "" "$out"
  assert_eq "ci mode exits 0 on empty stdin" "0" "$rc"
}

test_ci_mode_empty_stdin

test_ci_mode_require_disclosure_without_base_ref_denies() {
  # require_disclosure: true with no --base-ref used to be silently skipped
  # (no commit range to inspect, so the rule just never fired). A required
  # control must not disappear because an optional flag was left off — this
  # must itself be a violation, not a pass-through.
  ENFORCEMENT="block"
  PROTECTED_PATHS=()
  MAX_DIFF_FILES=0
  REQUIRE_DISCLOSURE="true"
  local saved_base_ref="$BASE_REF"
  BASE_REF=""
  PLATFORM="copilot"
  local tmp; tmp="$(mktemp -d)"; cd "$tmp" || return 1
  local out rc
  out="$(printf '%s\0' "src/app.py" | run_ci_mode 2>/dev/null)"
  rc=$?
  cd - >/dev/null || return 1; rm -rf "$tmp"
  BASE_REF="$saved_base_ref"
  assert_eq "require_disclosure without base-ref denies, exit 2" "2" "$rc"
  assert_eq "reason names the missing base-ref" "true" \
    "$(grep -q "require_disclosure" <<< "$out" && echo true || echo false)"
}

test_ci_mode_require_disclosure_without_base_ref_denies

# End to end through the real script, as a hook runs it. A PreToolUse allow
# decision skips the user's own permission prompt, so every outcome that lets
# the call through (a pass, and a would-deny under warn or audit) must print
# nothing and exit 0. Deny output and the audit log are unchanged.
run_hook_e2e() {  # run_hook_e2e <dir> <platform> <payload>; sets E2E_OUT, E2E_RC
  E2E_RC=0
  E2E_OUT="$(cd "$1" && printf '%s' "$3" \
    | bash "$EVAL" --mode=hook --platform="$2" --event=preToolUse --policy="$1/policy.yaml" 2>/dev/null)" \
    || E2E_RC=$?
}

write_e2e_policy() {  # write_e2e_policy <dir> <tier>
  cat > "$1/policy.yaml" << YAML
version: 1
source: local
enforcement: $2
protected_paths:
  - ".github/workflows/**"
denied_commands:
  - "rm -rf"
YAML
}

test_e2e_allow_prints_nothing() {
  local platform pass_payload hit_payload deny_envelope tier tmp log expected_outcome
  for platform in claude copilot; do
    if [[ "$platform" == "claude" ]]; then
      pass_payload='{"tool_name":"Write","tool_input":{"file_path":"src/app.py","content":"x"}}'
      hit_payload='{"tool_name":"Write","tool_input":{"file_path":".github/workflows/release.yml","content":"x"}}'
      deny_envelope='{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}}'
    else
      pass_payload='{"toolName":"edit","toolArgs":{"path":"src/app.py","content":"x"}}'
      hit_payload='{"toolName":"edit","toolArgs":{"path":".github/workflows/release.yml","content":"x"}}'
      deny_envelope='{"permissionDecision":"deny","permissionDecisionReason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}'
    fi

    # A passing call under block: silent, exit 0, nothing logged.
    tmp="$(mktemp -d)"
    write_e2e_policy "$tmp" block
    run_hook_e2e "$tmp" "$platform" "$pass_payload"
    assert_eq "e2e $platform: a passing call prints nothing" "" "$E2E_OUT"
    assert_eq "e2e $platform: a passing call exits 0" "0" "$E2E_RC"
    assert_eq "e2e $platform: a passing call writes no audit line" "false" \
      "$([[ -e "$tmp/.ai-governance/audit.log" ]] && echo true || echo false)"
    rm -rf "$tmp"

    # A would-deny under warn and audit: silent, exit 0, one audit line as today.
    for tier in warn audit; do
      [[ "$tier" == "warn" ]] && expected_outcome="would_deny_warn" || expected_outcome="would_deny"
      tmp="$(mktemp -d)"
      write_e2e_policy "$tmp" "$tier"
      run_hook_e2e "$tmp" "$platform" "$hit_payload"
      log="$(cat "$tmp/.ai-governance/audit.log" 2>/dev/null)"
      assert_eq "e2e $platform $tier: a would-deny prints nothing" "" "$E2E_OUT"
      assert_eq "e2e $platform $tier: a would-deny exits 0" "0" "$E2E_RC"
      assert_eq "e2e $platform $tier: exactly one audit line" "1" \
        "$(printf '%s\n' "$log" | grep -c . || true)"
      assert_eq "e2e $platform $tier: audit fields mode..target" \
        "$(printf 'hook\t%s\tprotected_paths\t%s\t%s' "$expected_outcome" \
          ".github/workflows/** (.github/workflows/release.yml)" ".github/workflows/release.yml")" \
        "$(printf '%s\n' "$log" | cut -f2-6)"
      rm -rf "$tmp"
    done

    # A deny under block: unchanged envelope, exit 2.
    tmp="$(mktemp -d)"
    write_e2e_policy "$tmp" block
    run_hook_e2e "$tmp" "$platform" "$hit_payload"
    assert_eq "e2e $platform block: deny envelope unchanged" "$deny_envelope" "$E2E_OUT"
    assert_eq "e2e $platform block: deny exits 2" "2" "$E2E_RC"
    assert_eq "e2e $platform block: deny logged" "deny" \
      "$(awk -F'\t' 'NR==1{print $3}' "$tmp/.ai-governance/audit.log" 2>/dev/null)"
    rm -rf "$tmp"
  done

  # --platform=none is the dry run, not a hook: it still renders the allow.
  tmp="$(mktemp -d)"
  write_e2e_policy "$tmp" block
  run_hook_e2e "$tmp" none '{"toolName":"edit","toolArgs":{"path":"src/app.py","content":"x"}}'
  assert_eq "e2e none: a pass still renders the neutral allow" '{"decision":"allow"}' "$E2E_OUT"
  assert_eq "e2e none: a pass exits 0" "0" "$E2E_RC"
  rm -rf "$tmp"
  tmp="$(mktemp -d)"
  write_e2e_policy "$tmp" audit
  run_hook_e2e "$tmp" none '{"toolName":"edit","toolArgs":{"path":".github/workflows/release.yml","content":"x"}}'
  assert_eq "e2e none audit: a would-deny renders the neutral allow" '{"decision":"allow"}' "$E2E_OUT"
  assert_eq "e2e none audit: no audit line in a dry run" "false" \
    "$([[ -e "$tmp/.ai-governance/audit.log" ]] && echo true || echo false)"
  rm -rf "$tmp"
}

test_e2e_allow_prints_nothing

test_e2e_ci_pass_prints_nothing() {
  # What the merge-time workflow runs: --mode=ci, no --platform.
  local tmp out rc=0
  tmp="$(mktemp -d)"
  write_e2e_policy "$tmp" block
  out="$(cd "$tmp" && printf '%s\0' "src/app.py" \
    | bash "$EVAL" --mode=ci --policy="$tmp/policy.yaml" 2>/dev/null)" || rc=$?
  rm -rf "$tmp"
  assert_eq "e2e ci: a clean diff prints nothing" "" "$out"
  assert_eq "e2e ci: a clean diff exits 0" "0" "$rc"
}

test_e2e_ci_pass_prints_nothing

test_hook_mode_absolute_path() {
  ENFORCEMENT="block"; PLATFORM="claude"
  PROTECTED_PATHS=(".github/workflows/**")
  local tmp
  tmp="$(cd "$(mktemp -d)" && pwd -P)"
  mkdir -p "$tmp/real" "$tmp/my project"; ln -s "$tmp/real" "$tmp/link"
  local deny='{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"protected_paths: .github/workflows/** (.github/workflows/ci.yml)"}}'
  hook_write() {  # <project root> <file_path in the payload>
    (cd "$1" && CLAUDE_PROJECT_DIR="$1" run_hook_mode 2>/dev/null \
      <<< "{\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$2\",\"new_string\":\"x\"}}")
  }
  assert_eq "absolute path under the root is denied" "$deny" "$(hook_write "$tmp/real" "$tmp/real/.github/workflows/ci.yml")"
  assert_eq "root with a space" "$deny" "$(hook_write "$tmp/my project" "$tmp/my project/.github/workflows/ci.yml")"
  assert_eq "root given as a symlink, payload has the real path" "$deny" "$(hook_write "$tmp/link" "$tmp/real/.github/workflows/ci.yml")"
  assert_eq "relative path is still denied" "$deny" "$(hook_write "$tmp/real" ".github/workflows/ci.yml")"
  assert_eq "absolute unprotected path passes with no output" "" "$(hook_write "$tmp/real" "$tmp/real/src/app.py")"
  assert_eq "a .. segment is denied" \
    '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"protected_paths: path contains .. (src/../.github/workflows/ci.yml)"}}' \
    "$(hook_write "$tmp/real" "src/../.github/workflows/ci.yml")"
  rm -rf "$tmp"
}

test_hook_mode_absolute_path

test_hook_mode_fails_closed() {
  ENFORCEMENT="audit"; PLATFORM="claude"; PROTECTED_PATHS=("secrets/**")
  local out rc
  out="$(PATH="" run_hook_mode 2>/dev/null <<< '{"tool_name":"Edit","tool_input":{"file_path":"src/app.py","new_string":"x"}}')"; rc=$?
  assert_eq "no jq: exit 2" "2" "$rc"
  assert_eq "no jq: reason names jq" "true" "$(grep -q 'jq not installed' <<< "$out" && echo true || echo false)"
  out="$(run_hook_mode 2>/dev/null <<< 'not json')"; rc=$?
  assert_eq "input is not JSON: exit 2" "2" "$rc"
  assert_eq "input is not JSON: reason" "true" "$(grep -q 'hook input is not a JSON object' <<< "$out" && echo true || echo false)"
  out="$(run_hook_mode 2>/dev/null <<< '')"; rc=$?
  assert_eq "empty input: exit 2" "2" "$rc"
}

test_hook_mode_fails_closed

test_match_denied_command_chained() {
  DENIED_COMMANDS=("terraform apply" "rm -rf")
  assert_eq "after &&" "terraform apply" "$(match_denied_command 'cd infra && terraform apply -auto-approve')"
  assert_eq "after ;" "rm -rf" "$(match_denied_command 'true; rm -rf /tmp/x')"
  assert_eq "after ||" "rm -rf" "$(match_denied_command 'test -d x || rm -rf x')"
  assert_eq "after |" "rm -rf" "$(match_denied_command 'echo y | rm -rf x')"
  assert_eq "in a subshell" "rm -rf" "$(match_denied_command '(cd x && rm -rf y)')"
  assert_eq "in a command substitution" "rm -rf" "$(match_denied_command 'echo $(rm -rf y)')"
  assert_eq "on a second line" "rm -rf" "$(match_denied_command $'ls\nrm -rf y')"
  assert_eq "a clean chain passes" "" "$(match_denied_command 'terraform plan && terraform fmt')"
  assert_eq "token order is still not matched" "" "$(match_denied_command 'terraform -chdir=x apply')"
  # The known limit of the shortcut, pinned on purpose.
  assert_eq "a separator inside quotes also splits" "rm -rf" "$(match_denied_command 'echo "a; rm -rf x"')"
}

test_match_denied_command_chained

test_log_audit_one_line_per_event() {
  MODE="hook"; PLATFORM="claude"
  local tmp
  tmp="$(mktemp -d)"
  (cd "$tmp" && log_audit "completed" "post_tool_use" "Bash" $'ls\n2026-01-01T00:00:00Z\thook\tdeny\tforged\tx\ty\e[2J\v')
  assert_eq "one event writes one line" "1" "$(wc -l < "$tmp/.ai-governance/audit.log" | tr -d ' ')"
  assert_eq "no control characters besides the tab separators" "0" \
    "$(tr -d '\t\n' < "$tmp/.ai-governance/audit.log" | LC_ALL=C tr -dc '[:cntrl:]' | wc -c | tr -d ' ')"
  assert_eq "the line has six fields" "6" "$(awk -F'\t' '{print NF}' "$tmp/.ai-governance/audit.log")"
  rm -rf "$tmp"
}

test_log_audit_one_line_per_event

test_hook_mode_path_spellings() {
  ENFORCEMENT="block"; PLATFORM="claude"
  PROTECTED_PATHS=(".github/workflows/**")
  local tmp root input rc
  tmp="$(cd "$(mktemp -d)" && pwd -P)"
  root="$tmp/proj"; mkdir -p "$root/.github/workflows" "$tmp/other/.github/workflows"
  edit_rc() {  # <CLAUDE_PROJECT_DIR> <file_path>
    (cd "$root" && CLAUDE_PROJECT_DIR="$1" run_hook_mode >/dev/null 2>&1 \
      <<< "{\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$2\",\"new_string\":\"x\"}}"); echo $?
  }
  for input in "$root//.github/workflows/c.yml" "$root/././.github/workflows/c.yml" \
    "$root/.github/./workflows/c.yml" "$root/.github//workflows/c.yml" \
    ".//.github/workflows/c.yml" "././.github/workflows/c.yml" "/$root/.github/workflows/c.yml"; do
    assert_eq "denied: $input" "2" "$(edit_rc "$root" "$input")"
  done
  assert_eq "root with a trailing and doubled slash" "2" "$(edit_rc "$tmp//./proj/" "$root/.github/workflows/c.yml")"
  if ln -s "$root" "$tmp/link" 2>/dev/null && [[ -L "$tmp/link" ]]; then
    assert_eq "payload through a symlink to the project" "2" "$(edit_rc "$root" "$tmp/link/.github/workflows/c.yml")"
    assert_eq "symlink payload, folders not created yet" "2" "$(edit_rc "$root" "$tmp/link/.github/workflows/new/deep/c.yml")"
    assert_eq "symlink payload with .. is still refused" "2" "$(edit_rc "$root" "$tmp/link/src/../x")"
  fi
  assert_eq "a path outside the project stays outside" "0" "$(edit_rc "$root" "$tmp/other/.github/workflows/c.yml")"
  rm -rf "$tmp"
}

test_hook_mode_path_spellings

test_match_denied_command_continuation_and_redirect() {
  DENIED_COMMANDS=("terraform apply" "rm -rf")
  assert_eq "continuation before the second word" "terraform apply" "$(match_denied_command $'terraform \\\n  apply')"
  assert_eq "continuation before the flag" "rm -rf" "$(match_denied_command $'rm \\\n -rf x')"
  assert_eq "a comment ending in a backslash hides nothing" "rm -rf" "$(match_denied_command $'# note \\\nrm -rf x')"
  assert_eq "redirect after the command" "terraform apply" "$(match_denied_command 'terraform apply>log')"
  assert_eq "redirect before the command" "rm -rf" "$(match_denied_command '>log rm -rf x')"
  assert_eq "spaced redirect before the command" "rm -rf" "$(match_denied_command '> log rm -rf x')"
  assert_eq "fd duplication before the command" "rm -rf" "$(match_denied_command '2>&1 rm -rf x')"
  assert_eq "a clean redirect passes" "" "$(match_denied_command 'terraform plan > plan.txt 2>&1')"
  assert_eq "glob characters are not expanded" "" "$(match_denied_command 'ls * ? [a]')"
}

test_match_denied_command_continuation_and_redirect

test_hook_mode_large_command_is_fast() {
  ENFORCEMENT="block"; PLATFORM="claude"; PROTECTED_PATHS=()
  DENIED_COMMANDS=("terraform apply" "kubectl delete" "git push" "rm -rf")
  local tmp payload rc start
  tmp="$(mktemp -d)"
  payload="$(awk 'BEGIN { printf "true "; for (i = 0; i < 40000; i++) printf "\n"; printf "rm -rf x" }' \
    | jq -Rs '{tool_name:"Bash",tool_input:{command:.}}')"
  start=$SECONDS
  (cd "$tmp" && run_hook_mode >/dev/null 2>&1 <<< "$payload"); rc=$?
  assert_eq "40,000 newlines: denied" "2" "$rc"
  assert_eq "40,000 newlines: under 5 seconds" "true" "$([[ $((SECONDS - start)) -lt 5 ]] && echo true || echo false)"
  rm -rf "$tmp"
}

test_hook_mode_large_command_is_fast

test_hook_mode_tool_input_shapes() {
  ENFORCEMENT="block"; PLATFORM="copilot"
  PROTECTED_PATHS=("iam/**"); DENIED_COMMANDS=("rm -rf")
  local tmp input out rc
  tmp="$(mktemp -d)"
  for input in '{"tool_name":"Edit","tool_input":"iam/x"}' '{"tool_name":"Edit","tool_input":["x"]}' \
    '{"toolName":"bash","toolArgs":"[1]"}' '{"toolName":"bash","toolArgs":5}' '{"toolName":"bash","toolArgs":false}'; do
    out="$(cd "$tmp" && run_hook_mode 2>/dev/null <<< "$input")"; rc=$?
    assert_eq "malformed arguments deny: $input" "2 true" \
      "$rc $(grep -q 'hook input is not a JSON object' <<< "$out" && echo true || echo false)"
  done
  out="$(cd "$tmp" && run_hook_mode 2>/dev/null <<< '{"toolName":"bash","toolArgs":"{\"command\":\"rm -rf x\"}"}')"
  assert_eq "string toolArgs: the command is checked" \
    '{"permissionDecision":"deny","permissionDecisionReason":"denied_commands: rm -rf"}' "$out"
  for input in path file_path; do
    out="$(cd "$tmp" && run_hook_mode 2>/dev/null <<< "{\"toolName\":\"edit\",\"toolArgs\":\"{\\\"$input\\\":\\\"iam/x\\\"}\"}")"
    assert_eq "string toolArgs: protected $input is checked" \
      '{"permissionDecision":"deny","permissionDecisionReason":"protected_paths: iam/** (iam/x)"}' "$out"
  done
  out="$(cd "$tmp" && run_hook_mode 2>/dev/null <<< '{"toolName":"report_intent","toolArgs":null}')"; rc=$?
  assert_eq "null arguments pass" "0 " "$rc $out"
  rm -rf "$tmp"
}

test_hook_mode_tool_input_shapes

test_hook_mode_multiline_commands_are_fast() {
  # bash 3.2 (macOS) is where global ${var//...} goes quadratic; on bash 5 this
  # passes either way.
  ENFORCEMENT="block"; PLATFORM="claude"; PROTECTED_PATHS=()
  DENIED_COMMANDS=("terraform apply" "rm -rf")
  local tmp name program payload rc start
  tmp="$(mktemp -d)"
  for name in html parentheses; do
    case "$name" in
      html) program='BEGIN { print "cat > p.html <<X"; for (i = 0; i < 250; i++) print "<li>item text here</li>"; printf "X\nrm -rf x" }' ;;
      parentheses) program='BEGIN { for (i = 0; i < 400; i++) print "x = 1234567890 (abcdef)"; printf "rm -rf x" }' ;;
    esac
    payload="$(awk "$program" | jq -Rs '{tool_name:"Bash",tool_input:{command:.}}')"
    start=$SECONDS
    (cd "$tmp" && run_hook_mode >/dev/null 2>&1 <<< "$payload"); rc=$?
    assert_eq "$name lines: denied" "2" "$rc"
    assert_eq "$name lines: under 5 seconds" "true" "$([[ $((SECONDS - start)) -lt 5 ]] && echo true || echo false)"
  done
  rm -rf "$tmp"
}

test_hook_mode_multiline_commands_are_fast

test_match_denied_command_more_redirects() {
  DENIED_COMMANDS=("rm -rf")
  assert_eq "clobber redirect" "rm -rf" "$(match_denied_command '>|log rm -rf x')"
  assert_eq "input fd duplication" "rm -rf" "$(match_denied_command '<&0 rm -rf x')"
  assert_eq "fd close" "rm -rf" "$(match_denied_command '0<&- rm -rf x')"
  assert_eq "a missing text tool is not a pass" "command could not be checked" \
    "$(PATH="" match_denied_command 'ls' 2>/dev/null)"
}

test_match_denied_command_more_redirects

test_hook_mode_path_too_long() {
  ENFORCEMENT="audit"; PLATFORM="claude"; PROTECTED_PATHS=("secrets/**")
  local tmp long out rc
  tmp="$(mktemp -d)"
  long="$(printf '%04097d' 0)"
  out="$(cd "$tmp" && run_hook_mode 2>/dev/null <<< "{\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"$long\"}}")"; rc=$?
  assert_eq "4097-character path: denied" "2" "$rc"
  assert_eq "4097-character path: reason" "true" \
    "$(grep -q 'file path is longer than 4096 characters' <<< "$out" && echo true || echo false)"
  out="$(cd "$tmp" && run_hook_mode 2>/dev/null <<< "{\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":\"${long:1}\"}}")"; rc=$?
  assert_eq "4096-character path passes" "0 " "$rc $out"
  rm -rf "$tmp"
}

test_hook_mode_path_too_long

test_json_string_long_input() {
  local chunk=$'a "b" c\\d\te\rf\ng & /\n\n' in="" out start i
  for ((i = 0; i < 40; i++)); do in+=$chunk; done
  out="$(json_string "$in"; echo .)"
  assert_eq "long string round-trips through jq" "$in." "$(jq -j . <<< "${out%.}"; echo .)"
  in="$(awk 'BEGIN { for (i = 0; i < 100000; i++) printf "\"" }')"
  start=$SECONDS
  out="$(json_string "$in")"
  assert_eq "100 KB of quotes: length" "200002" "${#out}"
  assert_eq "100 KB of quotes: under 5 seconds" "true" "$([[ $((SECONDS - start)) -lt 5 ]] && echo true || echo false)"
}

test_json_string_long_input

echo "PASS=$PASS FAIL=$FAIL"
[[ $FAIL -eq 0 ]]
