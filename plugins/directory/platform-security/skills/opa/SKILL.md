---
name: opa
description: "Write, test, lint, explain and debug OPA Rego policies that Conftest runs on Terraform and Kubernetes files. Use when asked to write or explain a Rego policy, add _test.rego tests, fix a conftest or regal failure, or find why a deny rule does not fire. Not for Kyverno: use kyverno for that."
argument-hint: "[generate|test|validate|explain|debug] [policy description or file path]"
---

Write, test, validate, explain, and debug OPA Rego policies with Conftest.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

> **AI-agent behavior, not infra policy:** to gate what an AI coding agent (Copilot, Claude Code) can edit or run in a repo, use `/platform-skills:ai-governance` (a command of the full platform-skills plugin; skip this step if that plugin is not installed) — a different policy engine for a different input shape (tool calls and diffs, not Terraform/Kubernetes manifests).

---

## Interactive Wizard (fires when no arguments are provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. generate — write a new production-ready Rego policy
  2. test     — write _test.rego unit tests for an existing policy
  3. validate — run the full pipeline (fmt, lint, tests) against a directory
  4. explain  — translate an existing Rego policy into plain English
  5. debug    — diagnose why a policy is not firing as expected

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected, one at a time):
- **generate**: `Describe the policy — target resource type (Terraform/Kubernetes/GHA/Dockerfile) and what to deny or warn on:`
- **test**: `Paste the Rego policy to write tests for:`
- **validate**: `Provide the directory path containing your .rego files:`
- **explain**: `Paste the Rego policy to explain:`
- **debug**: `Describe the symptom — is the policy not firing, producing no output, or throwing an error? Paste the conftest output:`

Then proceed into the relevant mode below.

---

## Mode: generate

Write a production-ready Rego policy from a description.

Steps:
1. Ask for: target resource type (Terraform HCL, Kubernetes manifest, GitHub Actions workflow, Dockerfile, JSON/YAML), the rule logic (what to deny or warn on), and whether a named namespace is needed
2. Parse what Conftest sees — use `conftest parse <file>` to show the input shape if the user has a file, then write rules that match that shape exactly
3. Generate the policy file:
   - Start with a `# METADATA` block: `title`, `description`, `authors`, `entrypoint: true`
   - Declare `package <namespace>` — use `main` only when a single policy set applies; use a named package (`package terraform.iam`, `package k8s.pods`) for multi-domain repos
   - Add `import rego.v1` — it makes the policy use Rego v1 syntax on any Conftest version; Conftest v0.60.0 and later already default to v1 (`--rego-version v0` keeps the old syntax)
   - Use `deny` for hard failures, `warn` for advisory violations, `violation` for OPA framework integrations (Gatekeeper, Conftest policy sets)
   - Generate a descriptive `msg` that includes the offending resource name/value and a remediation hint
   - Use `some` for iteration, `in` for membership, `startswith`/`contains` for string matching
4. Show the Conftest command to test the policy against sample input
5. State CI placement: conftest runs **after `terraform validate`** and **before `terraform plan`** as a blocking gate — failing conftest must prevent plan from running

**Validation:** Test the policy against both a passing and a failing resource before deploying to CI:
```bash
# Should produce no output (policy passes)
conftest test --policy <dir> <passing-resource.yaml>

# Should produce a deny/warn message (policy fires)
conftest test --policy <dir> <failing-resource.yaml>
```
Both must behave as expected. A policy that never fires on a failing resource is not enforcing anything.

## Mode: test

Write `_test.rego` unit tests for a given policy.

Steps:
1. Read the policy to understand: package name, rule names, input shape
2. Generate a test file named `<policy>_test.rego` in the same directory:
   - Package: `package <namespace>_test` (e.g. `package terraform.iam_test`)
   - Add `import rego.v1`
   - Import the policy under test: `import data.<namespace>`
3. For each `deny`/`warn`/`violation` rule, write:
   - A **positive test** (rule fires): name prefixed `test_deny_` / `test_warn_`; assert `count(<rule>) == 1` or `count(<rule>) > 0`
   - A **negative test** (rule does not fire): name prefixed `test_allow_`; assert `count(<rule>) == 0`
4. Write a helper function that builds the input fixture for each case — keep fixtures minimal and focused on the attributes the rule actually checks
5. Run tests: `conftest verify --policy <dir>`

**Validation:** All tests must pass with zero skipped:
```bash
conftest verify --policy <dir>
# Expected: PASS - X tests, 0 failures, 0 skipped
# Skipped tests mean test fixtures are incomplete — fix before merging
```

## Mode: validate

Run the full policy validation pipeline against a directory.

Steps:
1. **Format check**: `conftest fmt <dir>/*.rego --check` — fails if any file is not canonically formatted
2. **Auto-format** (if check fails): `conftest fmt <dir>/*.rego` — rewrites in place
3. **Lint**: `regal lint <dir>` — reports style and correctness violations; fix each finding before continuing
4. **Unit tests**: `conftest verify --policy <dir>` — all `*_test.rego` files must pass
5. **Integration test** (if test data is available): `conftest test --policy <dir> <input-files>`
6. Report: PASS or list each failing step with the exact error and the fix

### Policies still in Rego v0 syntax

Conftest v0.60.0 and later read Rego v1 by default. A policy set written in v0 syntax (`deny[msg] { ... }`, no `if` or `contains`) stops loading after a Conftest upgrade. There are two ways forward.

Keep v0 for now: add `--rego-version v0` to `conftest test` and `conftest verify`. Conftest keeps the flag, so this is a valid holding position, and single files can move early by adding `import rego.v1`.

Upgrade the policies with the steps of the OPA upgrade guide (https://www.openpolicyagent.org/docs/latest/v0-upgrade/). They need an `opa` binary of version 1.0 or later; if it is missing, point to the OPA install page instead of installing it.

1. `opa check --v0-v1 <dir>` reports parse and compile errors
2. `opa check --v0-v1 --strict <dir>` reports what else breaks under v1, such as deprecated built-ins and duplicate imports
3. `opa fmt --write --v0-v1 <dir>` rewrites the files in place for v1. Run it on a clean working tree, so the diff holds this change only
4. `regal lint <dir>`, then `conftest verify --policy <dir>` without `--rego-version`: the unit tests must pass under the default before the flag is dropped from CI

## Mode: explain

Translate an existing Rego policy into plain English.

Steps:
1. Read the policy file — identify: package, rule names, types (deny/warn/violation), and the conditions
2. For each rule, explain in plain language:
   - **What it checks**: the resource type and attribute being evaluated
   - **What triggers it**: the condition that causes a deny/warn
   - **What the message says**: what a developer will see when this fires
   - **What is excluded**: any allow-list or exception conditions
3. Show the input shape the rule expects — map each `input.<field>` to the resource attribute it reads
4. Note any dependencies on `data.*` (external allow-lists or config)

## Mode: debug

Diagnose why a policy is not firing as expected.

Steps:
1. Collect: policy file, input file, and the `conftest test` or `conftest verify` output
2. Check input shape — extract only the paths the policy reads:
   ```bash
   # Extract every input.<path> reference from the policy
   grep -oE 'input\.[a-zA-Z0-9_.[\]]+' <policy-file> | sort -u
   # Build a targeted jq filter from those paths and run it
   conftest parse <input-file> | jq '{field1: .<path1>, field2: .<path2>, ...}'
   ```
   Compare each extracted path against the parsed output. A missing or mismatched key is the most common cause of silent policy failures.
3. Check in order:
   - **Namespace mismatch**: is the package name matching `--namespace` or `--all-namespaces`?
   - **Rule name**: does the rule start with `deny`, `warn`, or `violation`? Other names are silently ignored by Conftest
   - **Input shape mismatch**: identified above in step 2
   - **Partial vs complete rule**: is the rule a set comprehension (`deny[msg]`) or a boolean? Conftest expects set comprehensions for message output
   - **`import rego.v1` missing**: on Conftest before v0.60.0, `if`, `in`, `contains` may not work as expected without it; from v0.60.0 the default is Rego v1, so a policy still in v0 syntax (`deny[msg] { ... }`) breaks until it is converted or run with `--rego-version v0` (steps: validate mode, "Policies still in Rego v0 syntax")
   - **`some` missing**: iterating without `some` can cause unexpected behaviour in Rego v0 compatibility mode
4. State the most likely root cause with the exact line to fix
5. Show the corrected rule and how to verify it fires: `conftest test --policy <dir> <input>`

Reference: `references/opa.md` → OPA / Conftest Reference

## Corner cases

From the Conftest v0.71.1 options documentation.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| CI stays green although a `warn` rule fired | By default Conftest exits `1` only for `deny` or `violation` | Read the exit code of a warn-only run | Add `--fail-on-warn`: exit `1` means warnings only, `2` a failure |
| Every rule goes silent once `--combine` is added | `input` becomes an array of `{path, contents}` maps | `conftest parse --combine <files>` | Read `input[i].contents` in rules for combined runs |
| A rule that reads `data.*` never fires | Data files reach the policy only through `--data` | Look for `--data` (`-d`) in the command | Pass `--data <dir>` locally and in CI |
| A file with an unusual extension is parsed wrongly | The parser is chosen from the file extension | `conftest parse <file>` | Force it with `--parser <name>` |
