---
name: finops
description: "Estimate Terraform cost with Infracost, allocate cluster cost with OpenCost and enforce required cost tags. Use when asked what a PR will cost, who owns this spend, to enforce cost-center tags or find untagged resources. Not for a full PR review: use pr-review for that."
argument-hint: "[estimate|allocate|tags|audit] [path, PR or namespace]"
title: "FinOps Command"
sidebar_label: "finops"
custom_edit_url: null
---

Make cost visible before a change merges, attributable after it runs, and impossible to leave untagged.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

Read `references/finops.md` before responding. It holds the four-layer tag pattern and what each layer misses, the Infracost pull-request workflow, OpenCost configuration, and rollback. The working files are in `examples/finops`.

Infracost runs in the user's CI, through the Infracost action in that workflow. The user sets up the action's access to Infracost in their repository; never ask for that access or handle it yourself.

[//]: # (full-plugin-only)

The reference also covers the Infracost CLI, for a cost estimate on the user's machine before a push. The user signs in to the CLI themselves, and the CLI keeps its own key.

The required tag keys for this organisation are `${user_config.required_tag_keys}`. If that reads as a literal placeholder or is empty, it is not configured.

[//]: # (/full-plugin-only)

If the required tag keys are not known, ask; if nobody knows, use `owner, cost-center, environment` and say so.

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode dispatch

| Mode | What it does |
|---|---|
| `estimate` | Monthly cost difference of a Terraform change, which Infracost posts on the pull request from the workflow in `$PLATFORM_SKILLS_HOME/examples/finops/workflows/infracost.yml` |
| `allocate` | OpenCost via Flux, pointed at the user's Prometheus, with a per-cluster ID |
| `tags` | The four-layer tag enforcement for the user's keys: provider `default_tags` and validation, the Conftest policy and its tests, the AWS Config rule, the Kyverno policy (Audit first) |
| `audit` | Find untagged resources and unowned namespaces now: AWS Config compliance for `REQUIRED_TAGS`, namespaces missing cost labels, OpenCost's idle and unallocated cost |

## Rules

- Keep the tag key list identical in every layer, and state it once at the top of the output.
- Never suggest bypassing the CI gate for a single change; fix the tags or change the rule in Git.
- Treat Infracost output as a direction: name the usage assumptions it could not know.

## Corner cases

All four concern layer three, the AWS Config rule `REQUIRED_TAGS`.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| An untagged Lambda function or EKS cluster never shows as non-compliant | The rule evaluates a fixed list of resource types (EC2 and VPC resources, load balancers, RDS, Redshift, DynamoDB tables, S3 buckets, Auto Scaling groups, ACM certificates, CloudFormation stacks, CodeBuild projects); other types are not checked | The Resource Types list on the rule's documentation page | Rely on layers one and two for those types, and report untagged spend separately |
| A tagged resource is flagged, or an untagged one passes | AWS Config does not record tags for every resource type | Whether the resource's configuration item in AWS Config lists its tags, and refreshes when a tag changes | Treat the rule's result for that type as unreliable and cover it in CI |
| Remediation with `AWS-SetRequiredTags` does nothing | That AWS-managed automation document does not work as a remediation with this rule | The remediation action configured on the rule | Write your own Systems Manager automation document, or fix the tags in Terraform |
| A seventh required key is not enforced | The rule checks at most six tags, `tag1Key` to `tag6Key` | The rule's input parameters | Add a second rule for the remaining keys |

Source: AWS Config Developer Guide, [required-tags](https://docs.aws.amazon.com/config/latest/developerguide/required-tags.html), read on 2026-12-12.

## Output format

Every mode ends with:

- **Changes**, as exact files and fields
- **Blast radius**, in one line
- **Validation**, as commands (`opa test`, `conftest test`, `kubeconform`); for a cost change, the Infracost comment on the pull request
- **Rollback**

[//]: # (full-plugin-only)

A cost change can also be checked locally with `infracost diff`, once the user has signed in to the Infracost CLI (`references/finops.md` → Cost on pull requests).

[//]: # (/full-plugin-only)
