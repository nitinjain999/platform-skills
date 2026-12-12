---
name: github-actions
description: "Design, review, harden and debug GitHub Actions workflows: OIDC, SHA pinning, token permissions. Use when writing or fixing a file in .github/workflows, a CI job fails, you see Resource not accessible by integration, or OIDC login is rejected. Not for a zizmor audit: use zizmor for that."
argument-hint: "[design|security|review|debug] [workflow file path or description]"
---

# GitHub Actions Command

Structured guidance for designing, hardening, reviewing, and debugging GitHub Actions workflows.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Activation

```
/platform-cicd:github-actions design    # reusable workflow or job graph design
/platform-cicd:github-actions security  # OIDC, SHA pinning, token scoping, secrets hygiene
/platform-cicd:github-actions review    # production-readiness checklist for an existing workflow
/platform-cicd:github-actions debug     # diagnose a failing workflow or job
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. design    — reusable workflow, job graph, promotion pipeline
  2. security  — OIDC federation, SHA pinning, token scoping, secret hygiene
  3. review    — production-readiness checklist for an existing workflow file
  4. debug     — job failure, permission error, OIDC rejection, missing context

Enter 1–4 or mode name:
```

**Q2 — Context** (after mode selected):
- **design**: `Describe what the workflow should do — validate, build, promote, deploy?`
- **security**: `Paste the workflow file or describe the auth pattern you are using.`
- **review**: `Paste the workflow file or provide the path.`
- **debug**: `Paste the error output or describe the failure symptom.`

---

## Mode: design

**Triggers:** design, build workflow, create pipeline, reusable workflow, job graph, promote, deploy flow

Read `references/github-actions.md` before responding.

### Step 1 — Classify the workflow type

| Type | When to use |
|---|---|
| Reusable workflow (`workflow_call`) | Same job sequence needed across multiple repos or environments |
| Composite action | Same step sequence needed within job graphs — use `/platform-cicd:composite-actions` |
| Standard workflow | One-off or repo-specific, not shared |

### Step 2 — Apply the canonical job pattern

Every workflow should follow this job order:

```
validate → build → [test] → promote → [deploy]
```

- `validate`: lint, format, policy gates, unit checks — fast, no credentials
- `build`: image or artifact packaging — OIDC to registry
- `promote`: update version pin or overlay in Git — triggers GitOps reconciler
- `deploy`: guarded apply only if not using GitOps

Keep jobs small and named by intent. If a job is hard to name, it is doing too much.

### Step 3 — Reusable workflow structure

```yaml
# .github/workflows/validate.yml — called by other workflows
on:
  workflow_call:
    inputs:
      environment:
        required: true
        type: string
        description: "Target environment (dev | staging | prod)"
    secrets:
      token:
        required: true

jobs:
  validate:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
        with:
          token: ${{ secrets.token }}
```

### Step 4 — Promotion orchestration

Prefer updating Git over imperative deploys:

```yaml
# promote job — updates the version pin in the GitOps repo
promote:
  needs: build
  runs-on: ubuntu-latest
  permissions:
    contents: write
  steps:
    - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
    - name: Update image tag
      env:
        NEW_TAG: ${{ needs.build.outputs.image_tag }}
      run: |
        sed -i "s|image:.*|image: ghcr.io/org/app:${NEW_TAG}|" \
          deploy/overlays/${{ inputs.environment }}/kustomization.yaml
        git config user.email "ci@org.com"
        git config user.name "CI"
        git commit -am "chore: promote app to ${NEW_TAG} in ${{ inputs.environment }}"
        git push
```

**Handoffs:**
- Extracting repeated steps → `/platform-cicd:composite-actions`
- Terraform plan/apply in the workflow → `/platform-gitops:terraform`
- GitOps reconciler that picks up the promotion commit → `/platform-gitops:fluxcd` (Flux) or `/platform-gitops:argocd` (Argo CD); a reconcile or sync that keeps failing → `/platform-gitops:gitops`
- Keyless Google Cloud access from a workflow (Workload Identity Federation) → `/platform-cloud-ops:gcp`

---

## Mode: security

**Triggers:** OIDC, pin, SHA, token, permissions, secrets, secure, harden, federation

Read `references/github-actions.md` before responding.

Repositories with Kubernetes manifests or Helm charts: the posture gate is `/platform-security:kubescape ci` (signature-verified CLI install, fails PRs only on new findings). Do not use `kubescape/github-action`: its latest release bundles CLI v3.0.21 and its README pins `@main`.

### OIDC federation — AWS

```yaml
permissions:
  id-token: write    # required for OIDC token request
  contents: read

steps:
  - uses: aws-actions/configure-aws-credentials@dc15517bef6b1d2dbba9c6871a971c61ecfbc08e  # v6.3.2
    with:
      role-to-assume: arn:aws:iam::123456789012:role/github-actions-deploy
      aws-region: eu-north-1
```

IAM trust policy (scope to repo and branch):

```json
{
  "Condition": {
    "StringLike": {
      "token.actions.githubusercontent.com:sub": "repo:org/repo:ref:refs/heads/main"
    }
  }
}
```

### OIDC federation — Azure

```yaml
permissions:
  id-token: write
  contents: read

steps:
  - uses: azure/login@a641126d1b8aa4d1fa005f4f92df94a3a4c4c906  # v3.1.0
    with:
      client-id: ${{ secrets.AZURE_CLIENT_ID }}
      tenant-id: ${{ secrets.AZURE_TENANT_ID }}
      subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

### OIDC federation — Google Cloud

```yaml
permissions:
  id-token: write    # required for OIDC token request
  contents: read

steps:
  - uses: google-github-actions/auth@7c6bc770dae815cd3e89ee6cdf493a5fab2cc093  # v3.0.0
    with:
      project_id: payments-prod
      workload_identity_provider: projects/123456789012/locations/global/workloadIdentityPools/github/providers/payments-api
      service_account: gha-deployer@payments-prod.iam.gserviceaccount.com
```

`workload_identity_provider` is the full provider name: project number, pool and provider. `service_account` is the account the workflow acts as. Checkout must run before `auth`. Scope the trust on the Google side: the provider's attribute condition is the only gate into the pool, and without one any GitHub repository can present a token. The pool, provider and service account binding commands are in `/platform-cloud-ops:gcp identity`.

### SHA pinning checklist

```bash
# Resolve a tag to its commit SHA. Write the action's owner and repository out:
# gh api replaces a literal {owner} or {repo} with the current repository.
gh api repos/<owner>/<repo>/commits/<tag> --jq '.sha'

# See which kind of tag it is: "commit" (lightweight) or "tag" (annotated)
gh api repos/<owner>/<repo>/git/ref/tags/<tag> --jq '.object.type'
```

Add the version as a comment so reviewers can audit without resolving the SHA manually:

```yaml
uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
```

### Token scoping — minimum permissions per job

| Job type | Permissions needed |
|---|---|
| Read-only checkout | `contents: read` |
| Push a commit | `contents: write` |
| Create or comment on PR | `pull-requests: write` |
| Publish packages | `packages: write` |
| OIDC token request | `id-token: write` |
| Read Issues | `issues: read` |

Set `permissions: {}` at the workflow level to deny all, then grant per-job:

```yaml
permissions: {}   # deny all at workflow level

jobs:
  build:
    permissions:
      contents: read
      id-token: write
      packages: write
```

### Secret hygiene

- Store secrets in GitHub Environments, not at repository level, for deployment secrets
- Never print a secret in a `run:` step, not even to debug: GitHub masks the exact secret string, but a transformed copy (base64, JSON-escaped, split across lines) prints in clear
- Mask a value a step generates at runtime (a token returned by an API, for example) with the `::add-mask::` workflow command before anything can print it
- Rotate long-lived tokens on a schedule; prefer OIDC to eliminate them
- Audit secret usage: `gh secret list` and `gh secret list --env <env>`

---

## Mode: review

**Triggers:** review, audit, checklist, is this workflow safe, production ready

Ask the user to paste the workflow file or provide the path. Then evaluate against:

**CRITICAL (must fix before merge)**

```
❌ External `uses:` with mutable tag (@v4, @main, @latest) — supply chain risk; pin to full SHA
❌ `permissions: write-all` or no permissions block — grants all scopes by default
❌ `${{ github.event.*.body }}` or PR title interpolated in run: — script injection risk
❌ Long-lived cloud credentials stored as secrets — replace with OIDC
❌ `pull_request_target` with checkout of the PR head — arbitrary code execution risk
```

**WARNING (should fix)**

```
⚠️  No concurrency group — parallel runs on same branch can conflict or double-deploy
⚠️  No timeout-minutes on jobs — a hung job blocks runners indefinitely
⚠️  Secrets passed to untrusted third-party actions — scope secrets to first-party or audited actions only
⚠️  Environment protection rules not used for production deploys
⚠️  No required status checks on the branch protection rule this workflow targets
```

**INFORMATIONAL**

```
ℹ️  No dependabot.yml for github-actions ecosystem — action versions will drift
ℹ️  Reusable workflow could replace copy-pasted job sequence
ℹ️  Job name does not describe intent clearly
```

Report format:

```
## Review: <workflow-name>

### CRITICAL (N findings)
❌ Line 12: uses: actions/checkout@v4 — pin to SHA. Current SHA: <sha>

### WARNING (N findings)
⚠️  No concurrency group defined

### INFORMATIONAL (N findings)
ℹ️  No dependabot.yml for the github-actions ecosystem

### Score: N/15 — Poor | Fair | Good | Excellent
```

---

## Mode: debug

**Triggers:** failing, error, permission denied, OIDC, 401, 403, missing context, debug, not working

Identify the failure layer first:

```
1. Syntax / parse error          → workflow YAML invalid
2. Permission / auth error       → token scoping, OIDC trust, secret missing
3. Missing context               → expression evaluates to empty, wrong event trigger
4. Action version mismatch       → SHA pinned to a version with a breaking change
5. Runner environment            → tool not available on runner image
6. Downstream service error      → cloud API, registry, or deploy target failing
```

### Diagnosis by error type

**`Resource not accessible by integration` / `403`**

```yaml
# Check the permissions block — add the missing scope
permissions:
  contents: write       # missing if you get 403 on git push
  pull-requests: write  # missing if you get 403 on PR comment
  id-token: write       # missing if OIDC token request fails
```

**OIDC rejection (`Not authorized to perform sts:AssumeRoleWithWebIdentity`)**

1. Confirm `id-token: write` is set on the job
2. Check the IAM trust policy `sub` condition matches the exact repo/branch/env
3. Confirm the workflow is running from the branch/environment specified in the condition
4. For environment-scoped trust: `repo:org/repo:environment:production` — job must use `environment: production`

Work out the `sub` claim from the run's context instead of requesting the OIDC token in a step: a step that fetches the token holds a live credential, and one wrong `echo` puts it in the log.

```yaml
# Temporary debug step: prints the inputs to the default sub claim, no token involved
- name: Show OIDC subject inputs
  env:
    REPO: ${{ github.repository }}
    EVENT: ${{ github.event_name }}
    REF: ${{ github.ref }}
  run: |
    echo "repo=$REPO event=$EVENT ref=$REF"
    # Default sub, first match wins:
    #   job sets environment: <name>  -> repo:<repo>:environment:<name>
    #   pull_request event            -> repo:<repo>:pull_request
    #   anything else                 -> repo:<repo>:ref:<ref>
```

A repository or organization can replace the default format. Check with `gh api repos/<owner>/<repo>/actions/oidc/customization/sub`: `"use_default": false` means the claim is built from `include_claim_keys` instead. Compare the result with the trust policy's `token.actions.githubusercontent.com:sub` condition.

**Expression evaluates to empty**

```yaml
# Workflow inputs are empty in non-workflow_call events
# Guard with:
- if: ${{ inputs.environment != '' }}
```

**`Context access might be invalid`**

Caused by accessing a context that does not exist for the triggering event (e.g. `github.event.pull_request` on a `push` event). Check which contexts are available for the trigger.

### Validation command

```bash
# Lint the workflow file locally before pushing — syntax, expressions, shell
actionlint .github/workflows/<workflow>.yml

# Audit the same file for security findings — a valid workflow can still be unsafe
zizmor --strict-collection .github/workflows/<workflow>.yml

# Check recent run failures with full logs
gh run list --workflow <workflow>.yml --limit 10
gh run view <run-id> --log-failed
```

`actionlint` and `zizmor` do not overlap. `actionlint` answers "is this workflow **valid**" (syntax, expression types, `shellcheck` on `run:`). `zizmor` answers "is this workflow **safe**" (template injection, credential persistence, unpinned `uses:`, over-broad `permissions:`, impostor commits). Run both. For the full audit catalogue, policy file, and CI gate: `/platform-cicd:zizmor`.

### Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A job pushes a commit or tag (the promote job) and no `push` workflow starts | Events created with the repository's `GITHUB_TOKEN` do not create workflow runs. Only `workflow_dispatch` and `repository_dispatch` always do, and a pull request it opens or updates gets runs that wait for approval | `gh run list --workflow <workflow>.yml --limit 5` shows no run for the pushed SHA | Push with a GitHub App installation token, or start the next workflow with `workflow_dispatch` |
| Pull request from a fork: secrets are empty and a write call returns `Resource not accessible by integration`, although `permissions:` grants write | Apart from `GITHUB_TOKEN`, secrets are not passed to a run triggered from a fork, and `permissions:` can add or remove read access for a fork but typically cannot grant write | `github.event.pull_request.head.repo.fork` is `true` for that run | Skip the writing step for forks with that condition. Do not switch to `pull_request_target` and check out the pull request head (Common mistakes) |
| A required check is green although its job never ran | A skipped job reports its status as Success and does not block the merge, even when it is a required check | `gh run view <run-id> --json jobs --jq '.jobs[] \| [.name, .conclusion] \| @tsv'` shows `skipped` for the job | Do not hang a required check on a job whose `if:` can skip it, and do not skip a required workflow with `paths` or `branches` filters: GitHub's documentation says not to |
| A pull request sits in the merge queue and the merge fails | Required checks run by Actions are not triggered for a merge group unless the workflow also has the `merge_group` trigger, so the required status is never reported | The workflow's `on:` has `pull_request` and no `merge_group` | Add `merge_group:` to `on:` in every workflow that provides a required check |
| A SHA resolved from a tag is not a commit | For an annotated tag, `git/ref/tags/<tag>` returns the tag object: `.object.type` is `tag`, not `commit`. `azure/login` `v3.1.0` is one | `gh api repos/<owner>/<repo>/git/ref/tags/<tag> --jq '.object.type'` | Resolve with `gh api repos/<owner>/<repo>/commits/<tag> --jq '.sha'`, which returns the commit for both kinds of tag |
| `gh api repos/{owner}/{repo}/...` returns 404, or data for the wrong repository | `gh api` replaces a literal `{owner}`, `{repo}` or `{branch}` with the repository of the current directory, or the one in `GH_REPO`, so an action's tag is looked up in your own repository | `gh api --help` describes the placeholders | Write the action's owner and repository out in full |

---

## Common mistakes

- **`pull_request_target` + PR head checkout** — runs with write permissions and access to secrets; combined with checkout of untrusted code this allows secret exfiltration. Never checkout `${{ github.event.pull_request.head.sha }}` in a `pull_request_target` workflow. `actions/checkout` v7 refuses to check out fork pull request code under `pull_request_target` and `workflow_run` unless the step sets `allow-unsafe-pr-checkout: true`; treat that input as a review finding, not as the fix for the refused checkout.
- **Mutable action tags** — `@v4` can be rewritten by the action author; a supply chain compromise silently executes attacker code. Always pin to SHA.
- **Over-scoped `GITHUB_TOKEN`** — default permissions can be broad depending on repo settings. Always set an explicit `permissions:` block.
- **Forgetting OIDC requires the job's environment to match the trust policy** — if the trust uses `environment:production`, the job must declare `environment: production` or the token request is rejected.
- **`workflow_dispatch` with no input validation** — inputs are free-text by default. Use `type: choice` for enum inputs and validate string inputs in the first step.

---

## Reference

Full guidance: `references/github-actions.md`

For composite action scaffolding and review: `/platform-cicd:composite-actions`

For workflow security auditing with zizmor (audit catalogue, `zizmor.yml` policy, auto-fix, CI gate, pre-commit): `/platform-cicd:zizmor`

Examples:
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/github-actions/terraform-cicd.yml` — Terraform plan + apply with OIDC
- `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/github-actions/container-build.yml` — Docker build + GHCR push
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.0/examples/github-actions/reusable-workflows/` — reusable workflow patterns
