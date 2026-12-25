# Audit Fixes, Renovate Unblock and Skill Map Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the next release with the 15 findings of the 2026-12-25 audit fixed, the nine open Renovate pull requests merged, and a "which skill when" map published.

**Architecture:** Six pull requests. PR A unblocks CI and merges first, alone. PRs B to E touch different files and can be built in parallel, then merged one at a time. PR F is the release (content PR, pin PR, tag), as CONTRIBUTING.md describes. Every fix is a small edit to an existing file with one test that fails before it.

**Tech Stack:** Bash (3.2 compatible for hook scripts), `jq`, `yq`, GitHub Actions, `gh`, Node's built-in test runner (`node:test`, no new dependency), Renovate.

**Spec:** The "Findings" table below. It is the audit of `main` at `86a6eb7` (tag `v2.0.4`), run on 2026-12-25. Each row was reproduced before it was written down.

## Decisions

Settled with the owner on 2026-12-25.

| # | Decision | Settled as | Task |
|---|---|---|---|
| D1 | Release number. The request said "2.10.0"; the Dec 12 plan calls the next release "2.1". | `2.1.0` | 18 |
| D2 | Renovate Gate: remove it, keep it for manual runs only, or keep it and raise the Copilot quota. | Remove. It fails every Renovate pull request with "429 quota exceeded", and the Dec 12 plan says to remove it if it does not stay green for 30 days without a hand fix. | 2 |
| D3 | Tessl: remove it, or publish again. The tile is at 1.29.0 and the workflow last ran on 2026-07-05. | Remove | 16 |
| D4 | `tests/validate-ci.sh` (291 lines, no caller). | Delete, as the Dec 12 plan says | 14 |
| D5 | Where the interactive skill map lives in public. | `website/static/skill-map/`, served by the existing Pages site | 17 |
| D6 | Draft PR #322 (maintainer automations) also edits `tile.json` and `validate.yml`. | Merge it after this release; it then drops its `tile.json` hunk. | none |
| D7 | The version number in the Cursor and Copilot rule files. Cost of dropping it: a Cursor or Copilot user can no longer read the installed version in the file. | Drop it | 15 |
| D8 | "Validation Summary" as a required check. | Required, in a second ruleset that nobody can bypass | 4 |
| D9 | No `jq`, or hook input that is not JSON. | Deny in every enforcement tier, as for a missing `yq` | 7 |
| D10 | A path with a `..` segment. | Refuse it; do not resolve it | 6 |
| D11 | Chained commands. | Split on separators and accept the false deny on a quoted separator | 9 |

**Who does what:** the agent runs the GitHub steps in Tasks 2, 4 and 5 without asking (re-run on #335, the nine merges, the ruleset, issues #324 and #326). It pushes, opens and merges PRs A to E once "Validation Summary" is green. It prepares the release pull requests and stops before the `v2.1.0` tag for the owner's OK. PR A is built first; PRs B to E are built in parallel, each with its own reviewer.

## Findings

| # | Finding | Reproduction | Task |
|---|---|---|---|
| 1 | Protected paths miss absolute paths | `enforcement: block`, protect `.github/workflows/**`. An Edit of `.github/workflows/ci.yml` is denied; the same file as `/abs/project/.github/workflows/ci.yml` is allowed. Claude Code always sends absolute paths. | 6 |
| 2 | Gate fails open without `jq`, and on input that is not JSON | Remove `jq` from `PATH`: four "jq: command not found" lines, exit 0, call allowed | 7 |
| 3 | Installer overwrites its own backup | Install over your own `.cursorrules`, change the installed file (or upgrade), install again: `.cursorrules.bak` now holds the stock file and your original is gone | 11 |
| 4 | Lambda@Edge example: `/health` prefix and dot segments skip the checks | `/health/../api/admin` with no `Authorization` header passes; `/api/admin` returns 401 | 12 |
| 5 | A/B cookie is not honored | `/page` with cookie `ab=b` is served `/page`, not `/v2/page` | 12 |
| 6 | CloudFront Function: rules in the wrong order | `/product/123` becomes `/index.html` (the product rule can never run); `/public/../private/` passes the traversal block | 13 |
| 7 | **Withdrawn.** Deny reason never reaches Claude | Not a defect. Checked on 2026-12-25: on exit 2 Claude Code uses the reason of a JSON blocking decision when the hook printed one, and the evaluator prints one. No code change. | 8 |
| 8 | Chained commands bypass `denied_commands` | `terraform apply -auto-approve` is denied; `cd infra && terraform apply -auto-approve` is allowed | 9 |
| 9 | A newline in a command forges audit-log lines | A PostToolUse command with a newline and a fake row adds a second `deny` line to `.ai-governance/audit.log` | 10 |
| 10 | No required status check; `require_code_owner_review` is on with no CODEOWNERS file | Ruleset "Main" (id 14625918) has no `required_status_checks` rule | 3, 4 |
| 11 | 710 lines of release tests that nothing runs | No workflow or test calls `tests/release-consistency.sh` or `tests/validate-ci.sh`. Both pass today. | 14 |
| 12 | A run of Validate on `main` can be cancelled | `cancel-in-progress: true` with one group for every push to `main` | 3 |
| 13 | The version is typed in 8 files | `grep -rn "2\.0\.4"` outside `plugins/` and `CHANGELOG.md` | 15 |
| 14 | Tessl tile frozen at 1.29.0 | `tile.json` | 16 |
| 15 | Personal Gmail address in `marketplace.json`; `plugin.json` uses the noreply address | `.claude-plugin/marketplace.json:6` | 16 |
| R1 | All nine Renovate pull requests fail the `agent` check | Renovate Gate, step "Execute GitHub Copilot CLI": "429 quota exceeded". Not a code fault. | 2, 5 |
| R2 | #335 also fails "Skill Structure Checks" | `examples/gateway-api/gateway-api-validate.sh failed — run it directly for details`. It passes locally on `main`, the pull request does not touch it, and the other eight passed the same job in the same hour. The runner hides the validator's output, so the cause cannot be read from CI. | 1, 5 |

## Global Constraints

- No `Co-Authored-By: Claude` line, or any Claude or Anthropic co-author line, on any commit.
- Commit messages follow Conventional Commits, as the history does (`fix(ai-governance): ...`).
- Never push to `main`. One branch and one pull request per PR letter below. Merge with squash.
- Never hand-edit `plugins/platform-skills/` or `plugins/directory/`, and rebuild them only in the release PR (Task 18).
- `plugins/platform-guardrails/scripts/ai-governance-evaluate.sh` stays byte-identical to `examples/ai-governance/evaluate.sh`. After every evaluator edit: `cp examples/ai-governance/evaluate.sh plugins/platform-guardrails/scripts/ai-governance-evaluate.sh`.
- Hook scripts run on bash 3.2: no `mapfile`, no `${var,,}`, no associative arrays, no `globstar`.
- The evaluator prints nothing when it lets a call through. No explicit allow.
- Markdown under `skills/` and `references/` passes `bash scripts/directory-scan.sh <file>`.
- Run `bash tests/handbook-consistency.sh` before every push.
- Every pull request that changes behaviour adds its lines under `## [Unreleased]` at the top of `CHANGELOG.md` (add the heading if it is missing). PRs B to E all edit that section: rebase before merge and keep both sides.
- Never create `.learnings/` or `memory/` inside the repository.
- Before writing the name of a method, parameter or environment variable of an outside tool, read its documentation.

## Review Focus

Inputs the findings imply but the reproductions did not cover. Each has a test in the task that owns the code.

1. A project whose root is reached through a symlink, or whose path has a space: a protected path must still be denied (Task 6).
2. A denied command placed after `;`, `|`, `||`, a newline, or inside `( )` or `$( )`, not only after `&&` (Task 9).
3. A pull request that changes none of the file types Validate used to watch, once "Validation Summary" is required: the check must report, not hang (Task 3).
4. An installer run when a backup already exists, into a folder whose name has a space (Task 11).
5. An `ab` cookie that is not first in the header, and a cookie whose name only ends in `ab` (Task 12).

## File Structure

| File | Change | Task |
|---|---|---|
| `tests/validate-skill.sh` | Print a failed validator's output; add the AWS validator to the list | 1, 12 |
| `.github/workflows/renovate-gate.md`, `renovate-gate.lock.yml`, `.github/aw/actions-lock.json` | Delete | 2 |
| `renovate.json`, `.github/workflows/lint.yml`, `tests/scan-secrets.sh` | Remove the gate's leftovers | 2 |
| `.github/workflows/validate.yml` | Run on every pull request; never cancel a run on `main` | 3 |
| `.github/CODEOWNERS` | Create | 3 |
| `examples/ai-governance/evaluate.sh` and its guardrails copy | Findings 1, 2, 7, 8, 9 | 6 to 10 |
| `examples/ai-governance/tests/evaluate_test.sh`, `tests/guardrails-plugin.sh` | New tests | 6 to 10 |
| `references/ai-governance.md` | Say what changed | 6 to 10 |
| `install.sh`, `INSTALLATION.md` | Unique backup names | 11 |
| `tests/installer.sh` | Create; called from `tests/handbook-consistency.sh` | 11 |
| `examples/aws/cloudfront/lambda-edge/functions/viewer-request.js` | Findings 4, 5 | 12 |
| `examples/aws/cloudfront/functions/url-rewrite.js` | Finding 6 | 13 |
| `examples/aws/cloudfront/tests/edge-functions.test.js`, `examples/aws/aws-validate.sh` | Create | 12, 13 |
| `.github/workflows/release.yml`, `CONTRIBUTING.md` | Run `tests/release-consistency.sh` at release | 14 |
| `tests/validate-ci.sh` | Delete | 14 |
| `.cursorrules`, `.cursor/rules/platform-skills.mdc`, `.github/copilot-instructions.md`, `README.md`, `tests/editor-version-consistency.sh`, `tests/release-consistency.sh` | Version out of the rule files and the badge | 15 |
| `tile.json`, `.github/workflows/tessl-publish.yml`, `README.md`, `.claude-plugin/marketplace.json` | Tessl out; noreply address in | 16 |
| `docs/diagrams/`, `website/static/skill-map/`, `README.md`, `tests/skill-map.sh` | Skill map | 17 |

---

## PR A: unblock CI (branch `ci/unblock-renovate`)

### Task 1: Show a failed validator's output

**Files:**
- Modify: `tests/validate-skill.sh:465-469`

**Interfaces:**
- Produces: on failure, the last 40 lines of the validator's output, indented four spaces, under the `FAIL` line.

- [ ] **Step 1: See it hide the output**

```bash
sed -i '2i echo BOOM-MARKER; exit 1' examples/dora/dora-validate.sh
bash tests/validate-skill.sh 2>&1 | grep -c BOOM-MARKER
```
Expected: `0`.

- [ ] **Step 2: Capture and print the output**

Replace the `if bash "$script" >/dev/null 2>&1; then` block: capture with `out="$(bash "$script" 2>&1)"`, keep the `pass` line, and on failure call `fail "$script failed"` then `printf '%s\n' "$out" | tail -40 | sed 's/^/    /'`.

- [ ] **Step 3: See the output, then undo the marker**

```bash
bash tests/validate-skill.sh 2>&1 | grep -c BOOM-MARKER
git checkout examples/dora/dora-validate.sh
bash tests/validate-skill.sh | tail -3
```
Expected: `1`, then the script's usual pass summary.

- [ ] **Step 4: Commit**

```bash
git add tests/validate-skill.sh
git commit -m "test(validate): print a failed domain validator's output"
```

### Task 2: Remove the Renovate Gate (decision D2)

The gate posts a "safe to merge" comment; a person merges. Every Renovate rule already has `automerge: false`, so nothing else changes in who merges.

**Files:**
- Delete: `.github/workflows/renovate-gate.md`, `.github/workflows/renovate-gate.lock.yml`, `.github/aw/actions-lock.json`
- Modify: `renovate.json`, `.github/workflows/lint.yml:127-131`, `.gitattributes`, `CONTRIBUTING.md` (lines 247 and 515), `tests/renovate-coverage.sh` (scope comment, `EXCLUDE`, `SCOPE`), `tests/scan-secrets.sh` (one comment)

- [ ] **Step 1: Delete the three files**

```bash
git rm .github/workflows/renovate-gate.md .github/workflows/renovate-gate.lock.yml .github/aw/actions-lock.json
```

- [ ] **Step 2: Clean `renovate.json`**

- In the six rule descriptions that end "merged by renovate-gate" (lines 73, 90, 104, 113, 122, 155), write "merged by hand once Validation Summary is green".
- Delete the two rules that match `.github/workflows/*.md` (the `enabled: false` rule near line 137 and the `prBodyNotes` rule near line 192).
- In the two custom managers whose pattern ends `\\.(ya?ml|md)$`, write `\\.ya?ml$`, and take "gh-aw workflow sources" out of their descriptions.
- Delete `.github/workflows/*.lock.yml` from `ignorePaths`.

- [ ] **Step 3: Remove the lock-file exclusions**

Remove the `*.lock.yml` exclusion, and the comment that explains it, from `.github/workflows/lint.yml`, `.gitattributes`, the lint command in `CONTRIBUTING.md` and `tests/renovate-coverage.sh` (which also stops scanning `.md` files under `.github/workflows/`). Delete the "gh-aw workflow sources" bullet in `CONTRIBUTING.md`.

`tests/scan-secrets.sh` keeps its second check, the scan of workflow `.md` sources. It is a security check that reports "No agentic workflow sources found" and passes, and the script's self-exclusion comments depend on it. Change only the comment that names the deleted file.

- [ ] **Step 4: Verify no reference is left**

```bash
grep -rn "renovate-gate\|gh-aw\|gh aw\|lock\.yml" --exclude-dir=.git --exclude-dir=plugins --exclude=CHANGELOG.md --exclude-dir=plans .
bash tests/scan-secrets.sh
bash tests/handbook-consistency.sh
```
Expected: `grep` prints only the four comment lines of `tests/scan-secrets.sh` that describe its kept check, and the frozen copy under `evals/`; both scripts pass. `validate-renovate.yml` checks `renovate.json` on the pull request.

- [ ] **Step 5: Commit**

```bash
git add -A .github .gitattributes renovate.json CONTRIBUTING.md tests/scan-secrets.sh tests/renovate-coverage.sh CHANGELOG.md
git commit -m "ci: remove the Renovate Gate agentic workflow"
```

- [ ] **Step 6 (after merge, owner): close the two failure issues**

```bash
gh issue close 324 --comment "Renovate Gate was removed in <PR URL>: it failed on Copilot quota (429), not on the change."
gh issue close 326 --comment "Renovate Gate was removed in <PR URL>."
gh secret list
```
If `gh secret list` shows a secret only the gate used, delete it.

**If D2 becomes "manual runs only":** skip Steps 1 to 3. In `renovate-gate.md`, delete the `pull_request:` and `bots:` keys under `on:` and the `if:` line, run `gh aw compile renovate-gate --strict`, and commit both files.

### Task 3: Make Validate safe to require

**Files:**
- Modify: `.github/workflows/validate.yml:4-27` (trigger), `:55-57` (concurrency), and the step that greps for `pull_request_target` (near line 442)
- Create: `.github/CODEOWNERS`

**Interfaces:**
- Produces: a check named `Validation Summary` on every pull request to `main`, whatever files it changes. Task 4 requires that name.

- [ ] **Step 1: Add the failing guard**

Next to the `pull_request_target` guard, add a step that fails when the pull request trigger has a path filter:

```yaml
      - name: Validate must run on every pull request
        run: |
          # A workflow skipped by a path filter leaves its required check pending for ever.
          if [ "$(yq '.on.pull_request | has("paths")' .github/workflows/validate.yml)" = "true" ]; then
            echo "::error::validate.yml: remove 'paths:' from the pull_request trigger"
            exit 1
          fi
```
Run the same `yq` line locally. Expected: `true`.

- [ ] **Step 2: Remove `paths:` from the `pull_request` trigger**

Delete lines 7 to 27 (the `paths:` key and its list under `pull_request`). Keep the list under `push`. The `detect-changes` job already skips the jobs a change does not need, and `Validation Summary` counts a skipped job as passed. Run the `yq` line again. Expected: `false`.

- [ ] **Step 3: Give every push to `main` its own group**

```yaml
concurrency:
  # A pull request shares one group per branch, so a new push cancels the old run.
  # A push to main gets a group of its own, so no run on main is ever cancelled.
  group: validate-${{ github.head_ref || github.sha }}
  cancel-in-progress: true
```

- [ ] **Step 4: Create `.github/CODEOWNERS`**

```
# The ruleset "Main" requires a code owner's review; this file says who that is.
* @nitinjain999
```

- [ ] **Step 5: Verify and commit**

```bash
bash tests/handbook-consistency.sh
git add .github/workflows/validate.yml .github/CODEOWNERS CHANGELOG.md
git commit -m "ci(validate): run on every pull request and never cancel a run on main"
```
On the pull request, `gh pr checks` must list `Validation Summary` as passed.

### Task 4: Require the check (owner action, after PR A is merged)

The ruleset "Main" lets the Write role bypass every rule, which is how a single maintainer merges without a second reviewer. A check added there could be bypassed the same way. So the check goes in a second ruleset with no bypass list.

- [ ] **Step 1: Read the app id of the check**

```bash
gh api "repos/nitinjain999/platform-skills/commits/$(git rev-parse origin/main)/check-runs" \
  --jq '.check_runs[] | select(.name == "Validation Summary") | .app.id'
```
Expected: `15368` (GitHub Actions). Use the number it prints.

- [ ] **Step 2: Create the ruleset**

```bash
gh api -X POST repos/nitinjain999/platform-skills/rulesets --input - <<'JSON'
{
  "name": "Main required checks",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
  "bypass_actors": [],
  "rules": [{
    "type": "required_status_checks",
    "parameters": {
      "strict_required_status_checks_policy": false,
      "required_status_checks": [{"context": "Validation Summary", "integration_id": 15368}]
    }
  }]
}
JSON
```

- [ ] **Step 3: Verify**

Open any pull request whose `Validation Summary` is red or pending: the merge button is blocked and offers no bypass.

**Blast radius:** nobody, the owner included, can merge to `main` while `Validation Summary` is red. **Rollback:** Settings → Rules → "Main required checks" → Disabled.

### Task 5: Merge the nine Renovate pull requests (owner action)

- [ ] **Step 1: Re-run the failed job on #335**

```bash
gh run rerun 51774400992 --failed
gh pr checks 335 --watch
```
Expected: `Skill Structure Checks` passes, which confirms R2 was a network failure. If it fails again, tick "rebase/retry" in the pull request body so the run uses `main` with Task 1, then read the printed output and fix what it names before merging.

- [ ] **Step 2: Merge in this order, one at a time**

#331, #332, #328, #327, #333, #329, #330, #334, #335. For each:

```bash
gh pr checks <n> | grep "Validation Summary"
gh pr merge <n> --squash
```
The red `agent` check stays on old commits; it is not required and no longer runs. If a pull request shows a conflict, wait for Renovate to rebase it (`rebaseWhen: conflicted`).

- [ ] **Step 3: Confirm `main` is green**

```bash
gh run list --workflow validate.yml --branch main --limit 9
```
Expected: one completed, successful run per merge, none cancelled.

---

## PR B: governance gate (branch `fix/governance-gate`)

Tasks 6 to 10 edit one file. Do them in order, one commit each. Every task ends with the same three commands:

```bash
cp examples/ai-governance/evaluate.sh plugins/platform-guardrails/scripts/ai-governance-evaluate.sh
bash examples/ai-governance/tests/evaluate_test.sh    # expected: FAIL=0
bash tests/guardrails-plugin.sh                       # expected: no FAIL line
```

Tests follow the file's style: define `test_name() { ... }`, then call it on the next line. `run_hook_mode` never returns, so call it inside `$( )`.

### Task 6: Protected paths match absolute paths

**Files:**
- Modify: `examples/ai-governance/evaluate.sh` (`match_protected_path`, `run_hook_mode`), `references/ai-governance.md`
- Test: `examples/ai-governance/tests/evaluate_test.sh`, `tests/guardrails-plugin.sh:60`

**Interfaces:**
- Produces: `project_relative <path>` prints the path relative to the project root. Root is `${CLAUDE_PROJECT_DIR:-$PWD}`, stripped in both spellings: as given, and physical (`cd "$root" && pwd -P`). A leading `./` is stripped. A path outside the root is printed unchanged.
- Produces: `match_protected_path` prints `path contains ..` and returns 0 for a target with a `..` segment, after its "no protected paths" early return.

- [ ] **Step 1: Write the failing test**

```bash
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
```

In `tests/guardrails-plugin.sh`, after the existing "write to .github/workflows/ denied" check, repeat it with the payload Claude Code really sends:

```bash
  abs_payload="{\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$proj/.github/workflows/deploy.yml\",\"content\":\"x\"}}"
```
Expected result: exit 2, as for the relative payload.

- [ ] **Step 2: Run both to verify they fail**

Run: `bash examples/ai-governance/tests/evaluate_test.sh | tail -20`
Expected: FAIL on the three absolute-path cases and the `..` case; the relative case and the unprotected case pass.

- [ ] **Step 3: Implement**

Add `project_relative`. In `run_hook_mode`, after `path` is read: `path="$(project_relative "$path")"`. In `match_protected_path`, after the early return:

```bash
  # A lexical ".." can point anywhere, so it is refused, not resolved.
  case "/$target/" in
    */../*) echo "path contains .."; return 0 ;;
  esac
```

- [ ] **Step 4: Run the three closing commands**

Expected: `FAIL=0`, and the new guardrails check passes.

- [ ] **Step 5: Document, scan, commit**

In `references/ai-governance.md`, where `protected_paths` is described, add: patterns are relative to the project root; an absolute path under the root is made relative first; a path with a `..` segment is refused; a symlink inside the project that points at a protected file is not resolved, and the merge-time check is the backstop for that.

```bash
bash scripts/directory-scan.sh references/ai-governance.md
git add examples/ai-governance plugins/platform-guardrails/scripts/ai-governance-evaluate.sh tests/guardrails-plugin.sh references/ai-governance.md CHANGELOG.md
git commit -m "fix(ai-governance): match protected paths given as absolute paths"
```
The CHANGELOG line must tell a project that copied the evaluator to `.ai-governance/evaluate.sh` to copy the new one.

### Task 7: Fail closed without `jq` or on bad input

**Files:**
- Modify: `examples/ai-governance/evaluate.sh` (`run_hook_mode`, first lines), `references/ai-governance.md:51`
- Test: `examples/ai-governance/tests/evaluate_test.sh`

**Interfaces:**
- Produces: two new deny reasons under the existing rule code `policy_load_failed`: `policy_load_failed: jq not installed` and `policy_load_failed: hook input is not a JSON object`. Both deny under every enforcement tier, as the missing-`yq` case does.

- [ ] **Step 1: Write the failing test**

```bash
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
```

- [ ] **Step 2: Run it to verify it fails**

Expected: all five assertions fail (exit 0 today).

- [ ] **Step 3: Implement**

In `run_hook_mode`, before `stdin_json="$(cat)"`, check `command -v jq` and call `emit_decision "deny" "policy_load_failed: jq not installed" "policy_load_failed"`. After reading stdin, deny with the second reason unless `jq -e 'type == "object"'` accepts it. The `jq` check comes first because with an empty `PATH` there is no `cat` either.

- [ ] **Step 4: Run the three closing commands**

Expected: `FAIL=0`.

- [ ] **Step 5: Document and commit**

`references/ai-governance.md:51` says the evaluator is fail-closed on its own dependency failures. Add `jq` and unreadable hook input to that sentence.

```bash
git commit -am "fix(ai-governance): deny when jq is missing or the hook input is not JSON"
```

### Task 8: The deny reason reaches Claude

> **Withdrawn on 2026-12-25.** Step 1 found that the hooks reference does not say what the audit assumed: a JSON blocking decision printed before exit 2 supplies the reason. Only the sentence in `references/ai-governance.md` was added. Steps 2 to 5 were not done.

**Files:**
- Modify: `examples/ai-governance/evaluate.sh:91-95` (`emit_decision`, Claude branch), `references/ai-governance.md:41`
- Test: `examples/ai-governance/tests/evaluate_test.sh`

- [ ] **Step 1: Confirm the protocol**

Read the "Exit code 2" part of `https://code.claude.com/docs/en/hooks`. It must say that on exit 2 stderr goes to Claude and JSON on stdout is not read. If it says otherwise, stop and report.

- [ ] **Step 2: Write the failing test**

```bash
test_claude_deny_reason_on_stderr() {
  ENFORCEMENT="block"; PLATFORM="claude"; PROTECTED_PATHS=("secrets/**")
  local tmp err
  tmp="$(mktemp -d)"
  err="$(cd "$tmp" && run_hook_mode 2>&1 >/dev/null <<< '{"tool_name":"Edit","tool_input":{"file_path":"secrets/token","new_string":"x"}}')"
  rm -rf "$tmp"
  assert_eq "claude deny: the reason is on stderr" "protected_paths: secrets/** (secrets/token)" "$err"
}

test_claude_deny_reason_on_stderr
```

- [ ] **Step 3: Run it to verify it fails**

Expected: FAIL, actual is empty.

- [ ] **Step 4: Implement**

In the Claude deny branch, add `printf '%s\n' "$reason" >&2` before `exit 2`. Keep the JSON on stdout and the exit code: existing tests and the Copilot branch do not change.

- [ ] **Step 5: Run the three closing commands, document, commit**

In `references/ai-governance.md:41`, add that the evaluator also writes the reason to stderr, because that is the text Claude Code passes to the model on exit 2, with the date of the check in Step 1.

```bash
git commit -am "fix(ai-governance): write the deny reason to stderr for Claude Code"
```

### Task 9: Chained commands are checked

**Files:**
- Modify: `examples/ai-governance/evaluate.sh` (`match_denied_command`), `references/ai-governance.md:112`
- Test: `examples/ai-governance/tests/evaluate_test.sh`

**Interfaces:**
- Produces: `match_denied_command <command>` splits the command at `&&`, `||`, `;`, `|`, `&`, a newline, `(`, `)` and a backtick, then runs today's token-prefix match on each part. It prints the first entry that matches.

- [ ] **Step 1: Write the failing test**

```bash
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
```

- [ ] **Step 2: Run it to verify it fails**

Expected: the seven chained cases and the quoted case fail; the last two unquoted cases pass.

- [ ] **Step 3: Implement**

Replace each separator with a newline by parameter expansion (`${cmd//&&/$'\n'}` and so on, which bash 3.2 supports), then loop over the lines with `while IFS= read -r`. Put this comment above the split:

```bash
  # shortcut: a separator inside quotes also splits (echo "a; rm -rf x" is denied), use a real shell parser if false denials are reported
```

- [ ] **Step 4: Run the three closing commands, document, commit**

In `references/ai-governance.md:112`, say that chained commands, subshells and command substitutions are now checked part by part, and that a `sudo` or `env VAR=x` prefix, an alias, a variable and a quoted separator are still not handled.

```bash
git commit -am "fix(ai-governance): check every part of a chained command"
```

### Task 10: One audit line per event

**Files:**
- Modify: `examples/ai-governance/evaluate.sh:245-253` (`log_audit`), `references/ai-governance.md` ("Audit logging")
- Test: `examples/ai-governance/tests/evaluate_test.sh`

- [ ] **Step 1: Write the failing test**

```bash
test_log_audit_one_line_per_event() {
  MODE="hook"; PLATFORM="claude"
  local tmp
  tmp="$(mktemp -d)"
  (cd "$tmp" && log_audit "completed" "post_tool_use" "Bash" $'ls\n2026-01-01T00:00:00Z\thook\tdeny\tforged\tx\ty')
  assert_eq "one event writes one line" "1" "$(wc -l < "$tmp/.ai-governance/audit.log" | tr -d ' ')"
  assert_eq "the line has six fields" "6" "$(awk -F'\t' '{print NF}' "$tmp/.ai-governance/audit.log")"
  rm -rf "$tmp"
}

test_log_audit_one_line_per_event
```

- [ ] **Step 2: Run it to verify it fails**

Expected: 2 lines, and 6 then 6 fields on two lines.

- [ ] **Step 3: Implement**

In `log_audit`, pass `detail` and `target` through `tr '\n\r\t' '   '` before the `printf`.

- [ ] **Step 4: Run the three closing commands, document, commit**

Under "Audit logging", add two sentences: newlines and tabs in a command are written as spaces, so one event is one line; the log holds commands as typed, tokens included, so it stays out of Git (the `generate` step ignores it) and out of any shared log store.

```bash
bash scripts/directory-scan.sh references/ai-governance.md
git commit -am "fix(ai-governance): keep each audit event on one line"
```

---

## PR C: installer (branch `fix/installer-backup`)

### Task 11: Keep every backup

**Files:**
- Modify: `install.sh:50-58` (`backup_if_changed`), `INSTALLATION.md:83`, `tests/handbook-consistency.sh` (add one call)
- Create: `tests/installer.sh`

**Interfaces:**
- Produces: a backup named `<file>.bak.XXXXXX` from `mktemp`. A second-resolution timestamp can repeat inside one run; `mktemp` cannot.

- [ ] **Step 1: Write the failing test**

```bash
#!/usr/bin/env bash
# install.sh must never lose a file it replaces.
set -euo pipefail
cd "$(dirname "$0")/.."

base="$(mktemp -d)"
trap 'rm -rf "$base"' EXIT
target="$base/my project"
mkdir -p "$target"
fail() { echo "FAIL: $1"; exit 1; }

echo "MY ORIGINAL RULES" > "$target/.cursorrules"
bash install.sh --cursor --target "$target" >/dev/null
echo "# local tweak" >> "$target/.cursorrules"
bash install.sh --cursor --target "$target" >/dev/null
bash install.sh --cursor --target "$target" >/dev/null   # nothing changed: no new backup

grep -qsx "MY ORIGINAL RULES" "$target"/.cursorrules.bak.* || fail "the first backup is gone"
grep -qs "# local tweak" "$target"/.cursorrules.bak.* || fail "the second backup is gone"
[ "$(find "$target" -maxdepth 1 -name '.cursorrules.bak.*' | wc -l)" -eq 2 ] || fail "expected two backups"
cmp -s .cursorrules "$target/.cursorrules" || fail "the new file was not installed"
echo "PASS: the installer keeps every backup"
```

- [ ] **Step 2: Run it to verify it fails**

Run: `bash tests/installer.sh`
Expected: `FAIL: the first backup is gone`.

- [ ] **Step 3: Implement**

In `backup_if_changed`: `bak="$(mktemp "${dest}.bak.XXXXXX")"`, copy to `$bak`, and log that name.

- [ ] **Step 4: Run it to verify it passes**

Run: `bash tests/installer.sh`
Expected: `PASS: the installer keeps every backup`. If it fails on the folder name, quote the path that broke in `install.sh`.

- [ ] **Step 5: Wire, document, commit**

Add to `tests/handbook-consistency.sh`, with the other sub-tests:

```bash
echo "Running installer tests..."
bash tests/installer.sh
```
In `INSTALLATION.md:83`, write "is saved as `.bak.<random>` first, and earlier backups are kept".

```bash
bash tests/handbook-consistency.sh
git add install.sh tests/installer.sh tests/handbook-consistency.sh INSTALLATION.md CHANGELOG.md
git commit -m "fix(install): keep every backup of a file the installer replaces"
```

---

## PR D: CloudFront examples (branch `fix/cloudfront-edge-examples`)

### Task 12: Lambda@Edge viewer-request

**Files:**
- Modify: `examples/aws/cloudfront/lambda-edge/functions/viewer-request.js:25-73`, `tests/validate-skill.sh` (`VALIDATE_SCRIPTS`)
- Create: `examples/aws/cloudfront/tests/edge-functions.test.js`, `examples/aws/aws-validate.sh`

`lambda-edge/main.tf` zips one `source_file`, so the test file is never packaged.

**Interfaces:**
- Produces, in this order: (1) a URI that contains `..` after `%2e` is decoded, in any letter case, returns status `'400'`; (2) a URI exactly equal to an entry of `BYPASS_PATHS` is returned untouched; (3) the `/api/` method and auth checks, unchanged; (4) the bucket is read from the `ab` cookie (`a` or `b`); only when there is none is one drawn and `x-ab-bucket` set; bucket `b` rewrites to `/v2` + URI in both cases.
- Produces: `examples/aws/aws-validate.sh`, which runs the test file and exits non-zero on a failure.

- [ ] **Step 1: Write the failing tests**

```js
'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { handler } = require('../lambda-edge/functions/viewer-request.js');

const req = (uri, { method = 'GET', headers = {} } = {}) => ({
  Records: [{ cf: { request: { uri, method, headers } } }],
});
const cookie = (value) => ({ cookie: [{ key: 'Cookie', value }] });

test('viewer-request', async (t) => {
  t.mock.method(Math, 'random', () => 0.9); // bucket "a" when no cookie decides

  assert.strictEqual((await handler(req('/health'))).uri, '/health');
  assert.strictEqual((await handler(req('/health'))).headers['x-ab-bucket'], undefined);
  assert.strictEqual((await handler(req('/health/../api/admin'))).status, '400');
  assert.strictEqual((await handler(req('/x/%2E%2e/api/admin'))).status, '400');
  assert.strictEqual((await handler(req('/api/admin'))).status, '401');
  assert.strictEqual((await handler(req('/api/admin', { method: 'POST' }))).status, '405');
  const authed = { authorization: [{ key: 'Authorization', value: 'Bearer abc' }] };
  assert.strictEqual((await handler(req('/api/admin', { headers: authed }))).uri, '/api/admin');

  assert.strictEqual((await handler(req('/page', { headers: cookie('ab=b') }))).uri, '/v2/page');
  assert.strictEqual((await handler(req('/page', { headers: cookie('theme=dark; ab=b; lang=en') }))).uri, '/v2/page');
  assert.strictEqual((await handler(req('/page', { headers: cookie('ab=a') }))).uri, '/page');
  const returning = await handler(req('/page', { headers: cookie('ab=b') }));
  assert.strictEqual(returning.headers['x-ab-bucket'], undefined);

  // "tab" only ends in "ab": it is not the A/B cookie.
  const other = await handler(req('/page', { headers: cookie('tab=b') }));
  assert.strictEqual(other.uri, '/page');
  assert.strictEqual(other.headers['x-ab-bucket'][0].value, 'a');

  Math.random.mock.mockImplementation(() => 0.1); // bucket "b"
  const fresh = await handler(req('/healthz'));
  assert.strictEqual(fresh.uri, '/v2/healthz'); // not a bypass path
  assert.strictEqual(fresh.headers['x-ab-bucket'][0].value, 'b');
});
```

- [ ] **Step 2: Run it to verify it fails**

Run: `node --test examples/aws/cloudfront/tests/edge-functions.test.js`
Expected: FAIL at `/health/../api/admin` (no `status`).

- [ ] **Step 3: Implement the four rules in `viewer-request.js`**

Use `BYPASS_PATHS.includes(uri)`. Read the cookie with one regular expression over all `cookie` header values, anchored so the name is exactly `ab`.

- [ ] **Step 4: Run it to verify it passes**

Run: `node --test examples/aws/cloudfront/tests/edge-functions.test.js`
Expected: `pass 1`, `fail 0`.

- [ ] **Step 5: Add the validator**

Create `examples/aws/aws-validate.sh`: `set -euo pipefail`, `cd` to its own folder, treat a missing `node` the way `examples/gateway-api/gateway-api-validate.sh` treats a missing `yq`, run `node --test cloudfront/tests/edge-functions.test.js`, print `All AWS example checks passed`. Add `"examples/aws/aws-validate.sh"` to `VALIDATE_SCRIPTS` in `tests/validate-skill.sh`.

- [ ] **Step 6: Update quoted copies, verify, commit**

```bash
grep -rn "BYPASS_PATHS\|startsWith(p)" skills references examples --include='*.md'
```
Bring every quoted copy in line, and run `bash scripts/directory-scan.sh` on each file changed under `skills/` or `references/`.

```bash
bash tests/validate-skill.sh | tail -3
git add examples/aws tests/validate-skill.sh CHANGELOG.md
git commit -m "fix(aws): honor the A/B cookie and refuse dot segments in the Lambda@Edge example"
```

### Task 13: CloudFront Function rule order

**Files:**
- Modify: `examples/aws/cloudfront/functions/url-rewrite.js:11-40`
- Test: `examples/aws/cloudfront/tests/edge-functions.test.js`

**Interfaces:**
- Consumes: the test file and validator from Task 12.
- Produces: rules in this order: traversal block (same decoding as Task 12, status code `400`), product rewrite, trailing slash, SPA rewrite. The runtime is `cloudfront-js-2.0`: `var` and plain functions only.

- [ ] **Step 1: Write the failing tests**

The file has no exports, so load it as text:

```js
const fs = require('node:fs');
const path = require('node:path');
const rewrite = new Function(
  fs.readFileSync(path.join(__dirname, '../functions/url-rewrite.js'), 'utf8') + '; return handler;'
)();
const cf = (uri) => rewrite({ request: { uri } });

test('url-rewrite', () => {
  const product = cf('/product/123');
  assert.strictEqual(product.uri, '/product');
  assert.deepStrictEqual(product.querystring, { id: { value: '123' } });
  assert.strictEqual(cf('/public/../private/').statusCode, 400);
  assert.strictEqual(cf('/%2e%2e/secret/').statusCode, 400);
  assert.strictEqual(cf('/a/.%2E/b').statusCode, 400);
  assert.strictEqual(cf('/x/../y.txt').statusCode, 400);
  assert.strictEqual(cf('/about/').uri, '/about/index.html');
  assert.strictEqual(cf('/dashboard/settings').uri, '/index.html');
  assert.strictEqual(cf('/assets/app.js').uri, '/assets/app.js');
});
```

- [ ] **Step 2: Run it to verify it fails**

Expected: FAIL at `/product/123` (`/index.html`).

- [ ] **Step 3: Reorder the four blocks and widen the traversal check**

- [ ] **Step 4: Run, verify, commit**

```bash
bash examples/aws/aws-validate.sh
git commit -am "fix(aws): order the CloudFront Function rules so each one can run"
```
Expected: `All AWS example checks passed`.

---

## PR E: release hygiene and the skill map (branch `chore/release-hygiene`)

### Task 14: Run the release tests; delete the dead one (decision D4)

**Files:**
- Modify: `.github/workflows/release.yml` (job `validate`, after "Check the directory plugins are a fresh build"), `CONTRIBUTING.md:243`
- Delete: `tests/validate-ci.sh`

- [ ] **Step 1: Add the step to `release.yml`**

```yaml
      - name: Release consistency checks
        run: bash tests/release-consistency.sh
```

- [ ] **Step 2: Delete `tests/validate-ci.sh` and its line in `CONTRIBUTING.md`**

Its sections are covered elsewhere: YAML and Markdown links by `validate.yml`, shell lint by `lint.yml`, versions by `tests/editor-version-consistency.sh`, the installer and adoption assets by `tests/release-consistency.sh`, JSON syntax by `release.yml`.

- [ ] **Step 3: Verify and commit**

```bash
bash tests/release-consistency.sh | tail -1
grep -rn "validate-ci" --exclude-dir=.git --exclude-dir=plugins --exclude=CHANGELOG.md --exclude-dir=plans .
git commit -am "ci(release): run the release consistency checks; remove the unused CI script"
```
Expected: `PASS: all release consistency checks passed`, then no output.

### Task 15: The version in fewer files (decision D7)

**Files:**
- Modify: `.cursorrules:1`, `.cursor/rules/platform-skills.mdc:7`, `.github/copilot-instructions.md:2`, `README.md:4`, `tests/editor-version-consistency.sh:53-63,82-86`, `tests/release-consistency.sh` ("Cursor rules" and "Copilot instructions" sections)

- [ ] **Step 1: Turn the tests around first**

In both test files, replace each "version matches" check for the three rule files with a check that the file holds no `[0-9]+\.[0-9]+\.[0-9]+` on its heading line. Run `bash tests/editor-version-consistency.sh`. Expected: three FAIL lines.

- [ ] **Step 2: Remove the version from the three rule files**

Drop ` v2.0.4` from the two Cursor headings and delete the `# Version:` line of the Copilot file.

- [ ] **Step 3: Make the README badge read the latest release**

```markdown
[![Version](https://img.shields.io/github/v/release/nitinjain999/platform-skills?color=0e1117)](CHANGELOG.md)
```
`README.md:130` ("Current release") and `INSTALLATION.md:40` keep their version; the tests already check them.

- [ ] **Step 4: Verify and commit**

```bash
bash tests/editor-version-consistency.sh | tail -1
bash tests/release-consistency.sh | tail -1
grep -rn "2\.0\.4" --exclude-dir=.git --exclude-dir=plugins --exclude=CHANGELOG.md --exclude-dir=plans --exclude-dir=node_modules . | cut -d: -f1 | sort -u
git commit -am "chore: keep the version out of the editor rule files"
```
Expected: both pass; the list is `.claude-plugin/marketplace.json`, `.claude-plugin/plugin.json`, `plugins/platform-guardrails/.claude-plugin/plugin.json`, `INSTALLATION.md`, `README.md`.

### Task 16: Tessl out, noreply address in (decision D3)

**Files:**
- Delete: `tile.json`, `.github/workflows/tessl-publish.yml`
- Modify: `README.md:10` (Tessl badge), `.claude-plugin/marketplace.json:6`

- [ ] **Step 1: Remove Tessl**

```bash
git rm tile.json .github/workflows/tessl-publish.yml
grep -rni "tessl" --exclude-dir=.git --exclude-dir=plugins --exclude=CHANGELOG.md --exclude-dir=plans .
```
Delete the README badge and anything else the `grep` prints. The published tile stays on the Tessl registry at 1.29.0 until the owner removes it there.

- [ ] **Step 2: Use the noreply address**

Set `owner.email` in `.claude-plugin/marketplace.json` to the value of `author.email` in `.claude-plugin/plugin.json`. Git history keeps the old value; this only stops new copies.

- [ ] **Step 3: Verify and commit**

```bash
bash tests/marketplace-pins.sh
bash tests/handbook-consistency.sh
git commit -am "chore: remove the Tessl tile; use the noreply address in the marketplace file"
```

**If D3 becomes "publish":** skip Step 1, set `version` in `tile.json` to the release number in Task 18, and run the "Tessl publish" workflow after the tag.

### Task 17: Publish the skill map (decision D5)

**Files:**
- Create: `website/skill-map/build.py`, `skills.json`, `icons.json`, `template.html` (the generator and its one data set; `website/` is not shipped in the plugin)
- Create: `website/static/skill-map/index.html`, `docs/diagrams/skill-map.drawio`, `docs/diagrams/skill-map.drawio.png` (the outputs; the 2.3 MB SVG export is not committed)
- Create: `tests/skill-map.sh`
- Modify: `README.md` (one link), `tests/handbook-consistency.sh` (one call)

**Interfaces:**
- Consumes: the generator, page and draw.io file built on 2026-12-25. They sit untracked in the main checkout at the paths above; a worktree does not have them, so copy them from `/home/nitinjain/Desktop/github/platform-skills/`.
- Produces: `python3 website/skill-map/build.py <repo>` reads `skills.json`, `icons.json`, `template.html` and each `skills/<name>/SKILL.md` frontmatter, and writes both outputs. It uses the standard library only and exits non-zero when a skill is missing from the data.

- [ ] **Step 1: Write the failing test**

A new skill must not be missing from the map:

```bash
#!/usr/bin/env bash
# Every skill folder appears in both forms of the skill map.
set -euo pipefail
cd "$(dirname "$0")/.."
rc=0
for dir in skills/*/; do
  name="$(basename "$dir")"
  for map in website/static/skill-map/index.html docs/diagrams/skill-map.drawio; do
    grep -q -- "$name" "$map" || { echo "FAIL: $name is not in $map"; rc=1; }
  done
done
[ "$rc" -eq 0 ] && echo "PASS: the skill map lists every skill"
exit "$rc"
```
Run: `bash tests/skill-map.sh`. Expected: FAIL, the two files are not in the repository yet.

- [ ] **Step 2: Add the generator and make its paths relative**

Copy the files in. In `build.py`, the default for `REPO` is a path on one machine: make it the repository root worked out from the script's own location, and write the page to `website/static/skill-map/index.html`. Run `python3 website/skill-map/build.py`, then `git status`: the two outputs must not change.

- [ ] **Step 3: Run the test, link, wire, commit**

Run: `bash tests/skill-map.sh`. Expected: PASS. In `README.md`, next to the command list, add "Not sure which command to use? Open the skill map" with a link to the page on the Pages site and to `docs/diagrams/skill-map.drawio`. Add the test to `tests/handbook-consistency.sh`.

```bash
git add docs/diagrams website/static/skill-map tests/skill-map.sh tests/handbook-consistency.sh README.md CHANGELOG.md
git commit -m "docs: add the which-skill-when map"
```

---

## PR F: release

### Task 18: Release (decision D1: `2.1.0`)

Follow CONTRIBUTING.md, "Release workflow". Nothing here is new.

- [ ] **Step 1: Content PR (branch `release/2.1.0`)**

- Set `2.1.0` in `.claude-plugin/plugin.json`, `plugins/platform-guardrails/.claude-plugin/plugin.json`, both `version` fields of `.claude-plugin/marketplace.json`, `INSTALLATION.md:40` and `README.md:130`.
- Rename `## [Unreleased]` in `CHANGELOG.md` to `## [2.1.0] - <date>`, and add one line for the dependency updates #327 to #335.
- Rebuild and check:

```bash
bash scripts/build-plugin.sh
bash scripts/build-directory-plugins.sh
bash tests/plugin-folder.sh --strict
bash tests/directory-plugins.sh --strict
bash tests/handbook-consistency.sh
```
Expected: all pass. If `directory-plugins.sh` reports a plugin over its text budget, move a skill in `scripts/directory-plugins.json` as its message says.

- [ ] **Step 2: Pin PR**

After the content PR is merged, on a new branch set every `source.sha` in `.claude-plugin/marketplace.json` to the merge commit. The pull request touches that one file.

```bash
bash tests/marketplace-pins.sh --release <merge commit>
```

- [ ] **Step 3: Tag**

```bash
git checkout main && git pull
bash tests/release-consistency.sh | tail -1
git tag v2.1.0 && git push origin v2.1.0
gh run watch "$(gh run list --workflow release.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
gh release view v2.1.0
```
Expected: "safe to tag v2.1.0", a successful Release run, and a published release.

**Rollback:** if the Release run fails, delete the tag (`git push origin :v2.1.0`), fix on a pull request, and tag again. If a fault is found after publication, set the `source.sha` values back to `b0b11a48561c943d84715bbb43b8c03ec923ad46` (2.0.4) in a pin PR.

---

## Not in this plan

- Redacting secrets in the audit log. Task 10 documents that the log holds commands as typed.
- A write to a protected path through the shell (`echo x > .github/workflows/ci.yml`). The merge-time check covers it, by design.
- Resolving symlinks inside a project, and `sudo` or `env` prefixes in `denied_commands`.
- Making `shellcheck and actionlint` a required check.
- Opening the pin PR automatically. Draft PR #322 carries `scripts/pin-release.sh` for that.
