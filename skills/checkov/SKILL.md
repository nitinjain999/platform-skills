---
name: checkov
description: "Scan Terraform source and plans for security misconfigurations with Checkov, then fix or baseline the findings. Use when asked to scan Terraform, run checkov, check IaC for security issues, fix a CKV_ finding, or add a checkov pre-commit hook."
argument-hint: "[static|plan|secrets|audit|multi|baseline|fix|scaffold] [path]"
title: "Checkov Command"
sidebar_label: "checkov"
custom_edit_url: null
---

Check that Checkov is installed and scan Terraform code for security misconfigurations — locally, before CI catches them.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/checkov.md` before responding. It contains all mode logic, the bootstrap check, provider detection, and fix patterns.

## Mode dispatch

Parse the first word of `$ARGUMENTS` as the mode. When `$ARGUMENTS` is empty, run the interactive wizard.

| Mode | What it does |
|---|---|
| `static` | Scan `.tf` source files; remote modules only after a yes |
| `plan` | `terraform init` (after a yes) → plan → JSON → Checkov `--deep-analysis` (use `--upgrade` flag to also upgrade providers) |
| `secrets` | Scan entire repo for hardcoded secrets (`--framework secrets --enable-secret-scan-all-files`) |
| `audit` | One-time secrets history scan across all commits (`--scan-secrets-history`) |
| `multi` | Scan Terraform + GitHub Actions + Dockerfiles + Helm in a single run |
| `baseline` | Create `.checkov.baseline` to snapshot existing violations |
| `fix` | Re-run scan and apply AI-generated patches to `.tf` files |
| `scaffold` | Generate `.checkov.yaml` config (SOC 2 / CIS / PCI / HIPAA variants) and/or `custom-checks/` |
| _(empty)_ | Interactive wizard — ask Q1 (mode) then Q2 (path/context) |

## Interactive Wizard

**Q1 — Mode?**
```
What do you need?
  1. static    — scan .tf source files  [default]
  2. plan      — terraform plan → Checkov deep analysis
  3. secrets   — scan entire repo for hardcoded secrets and tokens
  4. audit     — one-time scan of git commit history for leaked secrets
  5. multi     — scan Terraform + GitHub Actions + Dockerfiles + Helm together
  6. baseline  — snapshot existing violations (first-run brownfield)
  7. fix       — scan and apply AI-generated fixes to .tf files
  8. scaffold  — generate .checkov.yaml (SOC 2 / CIS / PCI / HIPAA) or custom-checks/

Enter 1–8 or mode name:
```

**Q2 — Path?** (ask after Q1)
```
Terraform root directory, or press Enter to scan current directory [default: .]:
```

Then proceed into the relevant mode section in `references/checkov.md`.

## Agent behavior

### Intent classification

Before asking any question, classify the user's intent from their free-text request:

| Intent signals | Mode |
|---|---|
| "scan", "check", "lint", "review my Terraform", "check my IaC" | `static` |
| "plan", "deep analysis", "live values", "against real state" | `plan` |
| "secrets", "hardcoded", "leaked credentials", "tokens in code", "secret scan" | `secrets` |
| "git history", "scan history", "ever committed", "old commits", "audit history" | `audit` |
| "scan everything", "multi-framework", "github actions", "dockerfiles", "helm" | `multi` |
| "existing repo", "too many findings", "noisy", "brownfield", "baseline" | `baseline` |
| "fix", "remediate", "resolve", "CKV_*" | `fix` |
| "set up", "configure", "pre-commit", "custom checks", ".checkov.yaml", "scaffold" | `scaffold` |

### Ask only for missing high-risk inputs

Do not pepper the user with questions. Only prompt for inputs where getting it wrong causes real harm:

| When to ask | Question |
|---|---|
| Multiple Terraform roots detected | "Which root? (1. terraform/aws/ 2. terraform/azure/ 3. All)" |
| Plan mode, multiple `*.tfvars` found | "Which var file? (1. staging.tfvars 2. production.tfvars 3. None)" |
| Plan mode, non-default workspace detected | "Currently on workspace '<name>' — continue? (y/N)" |
| Fix → Apply mode | "Apply these changes? (y/N)" — show unified diff first |
| scaffold writes a new file | "Write .checkov.yaml to <path>? (y/N)" |
| Remote module sources | "Remote modules found: fetch them with your git credentials? (y/N)" |
| Plan mode, no `.terraform/` | "Run `terraform init` in <root>? It fetches providers and modules with your credentials (y/N)" |
| Output files not in `.gitignore` | Show lines, then "Append to .gitignore? (y/N)" |

`--yes` skips none of the last three. These have a fixed answer, so the wizard has no question for them: output format (default `cli`), the bootstrap check (it runs before every scan, only reads tool versions and installs nothing), and pre-commit detection (a read-only check on every run).

## Corner cases

Situations where the normal path gives a wrong or confusing result (Checkov 3.4.14 documentation).

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A `#checkov:skip` comment works in `static`, but the same check fails when a plan JSON is scanned by hand | A plan file carries no comments. Checkov reads skip comments from the Terraform files only when `--repo-root-for-plan-enrichment` points at them | The plan scan's command line lacks that flag | Use `plan` mode, which passes it, or add `--repo-root-for-plan-enrichment <root>` |
| A skip comment has no effect in `static` | Checkov reads `checkov:skip=<check_id>:<reason>` only inside the scope of the block it suppresses | The result says `FAILED`, not `SKIPPED` with a `Suppress comment:` line | Move the comment inside the resource block. Always give the reason, with the owner and review date the reference asks for |
| A resource passes in `plan` and fails in `static` on CKV_AWS_217, CKV_AWS_233, CKV_AWS_237 or CKV_GCP_82 | These four checks read the `lifecycle` block, which a plan file does not store, so Checkov ignores them in plan scans | The check ID is one of the four | Take the `static` result as the answer for them |
| `--deep-analysis` finds nothing extra | It joins the plan graph to the graph of the Terraform files, so it is documented only together with `--repo-root-for-plan-enrichment` | The command has `--deep-analysis` without the other flag | Pass both, as `plan` mode does |
| A severity is wanted as the gate (`--check HIGH`, `--skip-check MEDIUM`) | Filtering by severity needs the platform integration with an API key; the open source run has check IDs only | The run has no API key | Gate by check ID or wildcard, for example `--skip-check CKV_AWS*`, or treat every failed check as blocking |
| A CI job with `--soft-fail-on` still exits non-zero | A failed check that matches neither `--soft-fail-on` nor `--hard-fail-on` is a hard fail by default. Adding `--soft-fail` flips exactly those unmatched results to pass | Which failed check is in neither list | Add that check to a list. Add `--soft-fail` only knowingly: every unmatched failure then passes |

## Cross-references

- `/platform-skills:terraform` — full validation pipeline (fmt → validate → tflint → checkov → plan)
- `/platform-skills:compliance` — SOC 2 control mapping and Checkov check IDs by TSC criterion
- `/platform-skills:supply-chain` — image signing, SBOM, and CVE scanning beyond IaC
