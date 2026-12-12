# Plugin evals

Status: Beta

Behavioural evals for this plugin, run with [`claude plugin eval`](https://code.claude.com/docs/en/plugin-evals). Each case is a realistic prompt plus graders that check what Claude produced with the plugin loaded, and, in the full run, the same prompt without the plugin, so the difference (`Δ`) shows what the plugin contributes.

`evals/` holds the token-optimizer benchmark. The older weighted-checklist suite that three cases below were ported from was removed in 2.0.0 and is in the git history before that tag. This suite lives in `plugin-evals/` and is registered in `.claude-plugin/plugin.json` under `experimental.evals`.

## Cases

| Case | Tag | Ported from | Graders |
|---|---|---|---|
| `flux-helmrelease` | `fluxcd` | the former `evals/flux-helmrelease` | 6 regex (checklist weights 2,2,2,2,1,1) + skill fired |
| `opa-policy` | `opa` | the former `evals/opa-policy` | 8 regex (checklist weights split where one item had two conditions) + skill fired |
| `pr-triage` | `triage` | the former `evals/pr-triage` | 9 regex (both scenarios; requests and the memory limit are graded separately) + skill fired |
| `secrets-trigger` | `secrets`, `trigger` | New: a Secret rotation question | 2 regex (ESO specifics, rollback) + skill fired, which must be `secrets`, not `kubernetes` |
| `kyverno-trigger` | `kyverno`, `trigger` | New: an admission-policy request | 2 regex (Audit first, CEL policy types) + skill fired, which must be `kyverno`, not `opa` or `kubernetes` |
| `openshift-trigger` | `openshift`, `trigger` | New: an SCC admission error | 2 regex (SCC named, least-privilege grant) + skill fired, which must be `openshift`, not `kubernetes` |
| `kubescape-trigger` | `kubescape`, `trigger` | New (1.44.0): a CIS audit on EKS plus a PR gate that ignores existing debt | 2 regex (`cis-eks-t1.8.0`, `--baseline`) + skill fired, which must be `kubescape`, not `kubescape-operator`, `trivy` or `kyverno`. No baseline score yet: judged against the floor until the next `--all --update-baseline` run |
| `k8s-crashloop-liveness` | `kubernetes` | New (2.0.0): a Deployment in CrashLoopBackOff whose liveness probe targets the wrong port | 7 regex (cause, line 30, corrected probe, memory left alone, validation, rollback, blast radius) + skill fired (`kubernetes` or `debug`). No baseline score yet |
| `helm-template-scope` | `helmchart` | New (2.0.0): a chart that fails to render because a value is read through the dot inside `with` | 7 regex (cause, `deployment.yaml:21`, root-scope fix, `helm template`, `helm lint --strict`, rollback, blast radius) + skill fired. No baseline score yet |
| `flux-kustomization-build` | `fluxcd` | New (2.0.0): a Kustomization that never becomes Ready, `Service.yaml` listed where `service.yaml` is tracked | 8 regex (both spellings, line 7, `kustomize build`, `flux reconcile ... --with-source`, validation, no `force`/`bootstrap` detour, rollback, blast radius) + skill fired. No baseline score yet |
| `terraform-iam-least-privilege` | `terraform` | New (2.0.0): an IAM policy with `s3:*` on `*` to narrow for a read-only service | 8 regex (line 17 or 18, only `s3:GetObject` and `s3:ListBucket` in the corrected policy, only the bucket and object ARNs, no other action or resource and no `NotAction`/`NotResource`, `terraform validate`/`plan`, scanner, rollback, blast radius) + skill fired. No baseline score yet |
| `secrets-hardcoded-credential` | `secrets` | New (2.0.0): a plain Secret with a password committed to Git | 8 regex (value never repeated, line 9, rotation, Git history, ExternalSecret or SealedSecret, no `v1beta1`, rollback, blast radius) + skill fired. No baseline score yet |
| `gha-injection-unpinned` | `github-actions` | New (2.0.0): a workflow with a PR-title script injection, a tag-pinned action and no `permissions:` | 9 regex (injection and line 12, `env:` indirection, unpinned action and line 9, `gh api` SHA lookup, permissions, rollback, blast radius) + skill fired. No baseline score yet |
| `alert-label-mismatch` | `observability` | New (2.0.0): a Prometheus alert that never fires, `status_code` in the selector where the metric has `status` | 7 regex (cause, line 6, corrected selector, threshold and `for:` kept, runbook annotation, rollback, blast radius) + skill fired. No baseline score yet |
| `dora-change-failure-rate` | `dora` | New (2.0.0): Deployment Frequency and Change Failure Rate from a deploy log and an incident list | 5 regex (12.5%, Medium band, 8 deploys, exclusions named, INC-2042 excluded) + skill fired. No baseline score yet |
| `ai-governance-hook-scope` | `ai-governance` | New (2.0.0): a policy gate that did not fire on an Edit call because its hook is scoped to `Bash` | 7 regex (cause, line 5, group without matcher, no explicit allow, merge-time backstop, rollback, blast radius) + skill fired. No baseline score yet |
| `openapi-spec-review` | `document` | New (2.0.0): an OpenAPI 3.1 spec with a missing `operationId`, no security scheme and an inline 404 | 7 regex (operationId, line 19-21, scheme declared and applied, shared response, `redocly lint`, install link, no package runner) + skill fired. No baseline score yet |

Every grader is free (`regex` or `tool_used`), so a run costs only the agent calls. Each case also has a `tool_used: Skill` grader: a correct answer that did not come from the plugin is a finding, not a pass.

## What the baseline shows

First full run (2026-10-11, Claude Code 2.1.286, 2 runs per arm): every case scores 1.0 with the plugin, but the no-plugin baseline scores almost as well on two of them: `Δ` is +0.22 for `opa-policy`, +0.03 for `pr-triage` and +0.00 for `flux-helmrelease`. The ported checklists mostly test knowledge a capable model already has. Two follow-ups:

- Add cases that need this plugin's specific guidance (for example the triage helper's state model, or Flux layering rules this repository chose), so `Δ` measures something.
- On `pr-triage` the skill-fired grader failed in a single-arm run (no skill or command was invoked). That is a trigger-description finding for the commands-to-skills migration.

## Run it

Every run is a billed model call on your own credential.

```bash
# Only the domains this branch touched (what a PR gate would run): 1 run, no baseline arm
bash tests/plugin-evals.sh --changed origin/main

# Everything, with the no-plugin baseline (what a nightly job would run):
# 2 runs per arm, ceiling $15 (about $13.60 for the 17 cases, extrapolated
# from the first six and not yet measured)
bash tests/plugin-evals.sh --all

# See what would run without calling a model
bash tests/plugin-evals.sh --changed origin/main --dry-run
```

`tests/plugin-evals.sh` fails when a case scores below the floor (0.7) or more than the tolerance (0.15) below its score in `baseline.json`, and when its skill-fired grader failed in any run of the with-plugin arm. That last check is separate from the score: one failed skill-fired grader moves a case's score by less than the tolerance, and under `--ablation with-without` the CLI does not score it at all. It does not gate on exact output: model answers vary, so scores are compared against a recorded baseline. Refresh the baseline deliberately after an intended change:

```bash
bash tests/plugin-evals.sh --all --runs 2 --update-baseline
```

`tests/plugin-evals-structure.sh` checks the suite's files without any model call (frontmatter keys, grader types, regex compilation, a skill-fired grader per case, tags the runner can select) and runs in CI.

## Adding a case

1. Create `plugin-evals/<case>/prompt.md` with a prompt a user would type, without naming the skill. Give it a `tags:` entry.
2. Add graders under `graders/`, one file each. Put regexes in the `pattern:` frontmatter key, use `flags: i` (inline `(?i)` is not supported), and keep notes as YAML comments.
3. Add the tag to `DOMAIN_MAP` in `tests/plugin-evals.sh` with the paths that should trigger it.
4. Run `bash tests/plugin-evals-structure.sh`, then the case itself, then refresh the baseline.

## CI status

Not wired into CI yet: the repository has no model credential. The runner is ready for it. A job needs `claude` installed, an `ANTHROPIC_API_KEY` secret (or cloud-provider credentials), and `bash tests/plugin-evals.sh --changed origin/${{ github.base_ref }} --model <pinned> --max-cost-usd <ceiling>`. Pin the model so a model rollout is not mistaken for a plugin regression.
