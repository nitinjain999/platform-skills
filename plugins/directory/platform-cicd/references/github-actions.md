# GitHub Actions Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user to run in their own terminal.

## Contents

- Scope
- Workflow design
- Reusable patterns
- Security controls
- Promotion orchestration

## Scope

Use GitHub Actions for:

- Pull request validation
- Terraform plan and apply orchestration
- Container build and publish
- Version bump or release automation
- Promotion workflows across environments

Do not let workflow files become the only place where platform architecture is defined.

## Workflow design

- Prefer reusable workflows and composite actions over copy-pasted job graphs.
- Keep jobs small and named by intent.
- Use required checks and branch protection to make platform policy enforceable.
- Expose target environment, region, or cluster in workflow inputs and logs.

## Reusable patterns

- `validate`: formatting, linting, policy, unit checks
- `plan`: Terraform plan or Kubernetes manifest render checks
- `build`: image or artifact packaging
- `promote`: controlled update of version pins or overlays
- `deploy`: guarded apply or merge-to-reconcile flow

## Security controls

- Use OIDC federation for AWS and Azure authentication.
- Limit token permissions per workflow.
- Prefer environment protection rules for production operations.
- Keep secrets centralized and minimize repository-level long-lived credentials.
- Pin all external `uses:` to a full commit SHA — tags are mutable and can be rewritten.

## Promotion orchestration

- Promote by updating immutable versions, not by rebuilding different artifacts per environment.
- If Flux or Argo CD is in use, have Actions update Git and let the reconciler deploy.
- If Terraform is in use, separate `plan` from `apply` and require approval for production.

## Composite actions

Composite actions package a sequence of steps into a single reusable `uses:` call. They are the preferred pattern for step-level DRY across workflows.

**Key rules:**
- `shell:` is required on every `run:` step — composite actions have no inherited default.
- Secrets cannot be accessed directly — pass as `required: true` inputs.
- Pin all external `uses:` to a full 40-character SHA.
- Never interpolate `${{ inputs.* }}` directly in `run:` — pass through `env:` to prevent shell injection.
- Use `${{ github.action_path }}` to reference files bundled with the action.
- Write `$GITHUB_STEP_SUMMARY` in every action for a rich job summary visible in the Actions UI.

**Full reference:** [references/composite-actions.md](composite-actions.md)

**Slash command:** `/platform-cicd:composite-actions generate` — guided interview → full repo scaffold → optional PR

**Working examples:**
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/docker-build-push/` — GHCR push, OIDC, multi-platform, job summary
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/notify-slack/` — Slack webhook, `::add-mask::`, secrets flow
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/k8s-deploy/` — kubectl, kubeconfig secret, cleanup post-step
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/terraform-plan/` — Terraform plan, OIDC, idempotent PR comment
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/security-scan/` — Trivy, severity gate, SARIF, annotations
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/release-tag/` — semver bump, `$GITHUB_OUTPUT` chaining, changelog
- `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/github-actions/composite-actions/pr-comment/` — `github-script`, upsert pattern, token scoping
