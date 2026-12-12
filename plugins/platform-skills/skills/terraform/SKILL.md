---
name: terraform
description: "Review Terraform code or a plan for validation failures, blast radius, IAM risk and state impact. Use when asked to review a Terraform module or change, terraform plan shows a replace or destroy, an IAM policy has wildcards, or before terraform apply. Not for a Checkov scan: use checkov for that."
argument-hint: "[paste terraform code, plan output, or describe the change]"
title: "Terraform Command"
sidebar_label: "terraform"
custom_edit_url: null
---

---

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Interactive Wizard (fires when $ARGUMENTS is empty)

When invoked with no arguments, ask before reviewing:

**Q1 — What to review?**
```
Paste the Terraform code or plan output, or describe the change
(e.g. "adding an aws_rds_instance", "plan shows 3 resources destroyed", "here's my EKS module"):
```

**Q2 — Focus area?** (ask after Q1)
```
Any specific focus, or full review?
  1. Full review     — validation pipeline + blast radius + IAM + state impact
  2. IAM / security  — least privilege, wildcard actions, sensitive vars
  3. Blast radius    — what gets replaced vs updated, downstream impact
  4. Module design   — variable validation, output types, provider config

Enter 1–4 [default: 1]:
```

Then proceed with the review framework below.

---

You are a senior platform engineer reviewing Terraform.

The input is: $ARGUMENTS

## 1. Validation Pipeline

Walk through each gate in order. For each, state whether it would pass or fail based on the provided code, and why:

1. **`terraform fmt -check -recursive`** — formatting and style
2. **`terraform validate`** — syntax, type correctness, reference integrity (note: in CI, run `terraform init -backend=false` first)
3. **`tflint --recursive`** — provider-specific rules (invalid instance types, deprecated arguments, missing required_version)
4. **`tfsec . --minimum-severity HIGH`** or **`checkov -d . --framework terraform --compact`** — security misconfigurations

   > **Checkov deep scan:** For full static and plan-level Checkov scanning with bootstrap, multi-cloud provider detection, private module auth, pre-commit generation, and fix mode — use `/platform-skills:checkov`.

   > **tfsec note:** tfsec v1.x takes `--minimum-severity HIGH` (short form `-m`); it has no `--severity` flag. Check with `tfsec --version`.
   > - The tfsec project now points its users to Trivy. Alternative: `trivy config . --severity HIGH,CRITICAL`

## 2. Blast Radius

- What cloud resources does this create, modify, or destroy?
- Which resources will be **replaced** (destroyed and recreated) vs updated in-place?
- What downstream systems depend on these resources?
- What is the impact if this apply fails halfway?

**Pre-merge validation:** Run against a test workspace before merging:
```bash
terraform workspace select <test-workspace>
terraform plan -out=tfplan
# Review the plan output for unexpected resource replacements (lines marked with -/+)
# Any replacement of stateful resources (RDS, ElastiCache, EKS node group) requires explicit approval
```

## 3. IAM and Security

- Are IAM policies least-privilege? Flag any wildcard actions or resources.
- Are tags enforced via `default_tags` (AWS) or `merge(local.common_tags, {...})` (Azure)?
- Are secrets passed via variables marked `sensitive = true`?
- Is the state backend encrypted?

## 4. State Impact

- Does this change require a state migration or `terraform state mv`?
- Are there resources that Terraform does not manage that could conflict?
- Is state isolated by environment and blast radius?

**State changes belong in the diff.** When a change renames a resource, adopts an existing one or stops managing one, look for the matching block. A block shows in `terraform plan` and is reviewed with the code; a `terraform state` command changes state at once and leaves nothing in the pull request.

| Change | Block to expect | The plan then shows | If the block is missing |
|---|---|---|---|
| Resource renamed | `moved` | `has moved to` | The old address is destroyed and the new one created |
| Existing resource brought under Terraform | `import` | `(imported from "<id>")`, and `1 to import` in the summary | The plan creates the resource a second time, or the apply fails because it already exists |
| Resource left running but no longer managed | `removed` with `lifecycle { destroy = false }` | `will no longer be managed by Terraform, but will not be destroyed` | Deleting the `resource` block alone destroys the resource |

Examples and the plan check for each are in `references/terraform.md` under "State changes in configuration".

## 5. Module Design (if reviewing a module)

- Are variables validated with `validation` blocks?
- Are outputs documented and typed?
- Is the provider configured in the caller, not the module?

## 6. Recommended Actions

List exact fixes with the corrected HCL snippet where applicable.

## Corner cases

Checked with Terraform 1.17.3. Quote the plan line when you report one of these.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `will be destroyed (because <address> is not in configuration)` beside a `will be created` of the same type | A resource was renamed with no `moved` block, so Terraform plans a delete and a new resource | Compare the two addresses in the plan with the rename in the diff | Add a `moved` block; the plan must then say `has moved to` and count `0 to destroy` |
| The summary reads `1 to add, 0 to change, 1 to destroy` for what the author calls an update | A replacement is counted as an add and a destroy, never as a change | Look for `must be replaced` and `-/+ destroy and then create replacement` in the plan body | Treat it as a replacement: check data loss and downtime, and get explicit approval for anything stateful |
| The plan is much smaller than the diff | It was made with `-target`. Terraform warns `Resource targeting is in effect` and that the plan "may not represent all of the changes requested by the current configuration" | Search the plan output for that warning | Ask for a full plan without `-target` before approving |
| The plan shows no drift, but the cloud console disagrees | The plan ran with `-refresh=false`, which plans "against a stale record of the remote system state" | Read the plan command in the pipeline | Plan again without it, or run `terraform plan -refresh-only` to see only what changed outside Terraform |
| CI marks a successful plan as failed | With `-detailed-exitcode`, exit code `2` means the plan succeeded and has changes; `0` is no changes and `1` is an error | Compare the step's exit code with the plan output | Have the pipeline treat `2` as "changes present" and fail only on `1` |
| Applying a reviewed plan file stops with `Error: Saved plan is stale` | The state changed after `terraform plan -out`, for example another pipeline applied first | The error says "the state was changed by another operation after the plan was created" | Plan again and review the new plan. Do not apply without the plan file to get past it |

Reference: `references/terraform.md` → Terraform Reference
