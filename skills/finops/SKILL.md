---
name: finops
description: "Estimate Terraform cost with Infracost, allocate cluster cost with OpenCost and enforce required cost tags. Use when asked what a PR will cost, who owns this spend, to enforce cost-center tags or find untagged resources. Not for a full PR review: use pr-review for that."
argument-hint: "[estimate|allocate|tags|audit] [path, PR or namespace]"
title: "FinOps Command"
sidebar_label: "finops"
custom_edit_url: null
---

Make cost visible before a change merges, attributable after it runs, and impossible to leave untagged.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies, ask only for what it leaves out, and ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

Read `references/finops.md` before responding. It holds the four-layer tag pattern and what each layer misses, the Infracost workflow and CLI, OpenCost configuration, and rollback. The working files are in `examples/finops`.

The required tag keys for this organisation are `${user_config.required_tag_keys}`. If that reads as a literal placeholder or is empty, it is not configured: use `owner, cost-center, environment` and say so.

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode dispatch

| Mode | What it does |
|---|---|
| `estimate` | Monthly cost difference of a Terraform change with Infracost; the PR workflow from `$PLATFORM_SKILLS_HOME/examples/finops/workflows/infracost.yml` |
| `allocate` | OpenCost via Flux, pointed at the user's Prometheus, with a per-cluster ID |
| `tags` | The four-layer tag enforcement for the user's keys: provider `default_tags` and validation, the Conftest policy and its tests, the AWS Config rule, the Kyverno policy (Audit first) |
| `audit` | Find untagged resources and unowned namespaces now: AWS Config compliance for `REQUIRED_TAGS`, namespaces missing cost labels, OpenCost's idle and unallocated cost |

## Rules

- Keep the tag key list identical in every layer, and state it once at the top of the output.
- Never suggest bypassing the CI gate for a single change; fix the tags or change the rule in Git.
- Treat Infracost output as a direction: name the usage assumptions it could not know.

## Output format

Every mode ends with:

- **Changes**, as exact files and fields
- **Blast radius**, in one line
- **Validation**, as commands (`opa test`, `conftest test`, `kubeconform`, `infracost diff`)
- **Rollback**
