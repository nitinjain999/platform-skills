# Per-skill review, 2026-12-12

Each skill was read against the latest release of the tool it covers and that tool's own documentation, on the day 2.0.0 was cut. Nine reviewers took one group of skills each. This file is their notes, kept as the backlog for 2.1.

For every skill there are five lines:

- **Latest checked**: the release and the page the skill was compared with.
- **Aligned in this pass**: what was wrong and is corrected in 2.0.0.
- **Out of date, not changed**: what is stale but was too large, or too uncertain, to change on release day.
- **Worth adding**: up to three additions, in order of value.
- **Verdict**: keep, improve or merge.

Result: 23 skills to keep as they are, 30 to improve, 1 to merge. `gcp` has no block: it was written on the same day against Google's documentation and ships as Preview. The router skill `platform-skills` was not reviewed.

Version pins named as stale below (Kingfisher, zizmor, the Falco chart, Velero, KEDA, cert-manager) are left to Renovate, which owns them.

## Summary

| Skill | Verdict | Why |
|---|---|---|
| `ai-governance` | keep | Body matches both vendors' current hook formats, never prints an allow decision, and states its bootstrap order. |
| `argocd` | keep | (Preview): current with the release line; lift Preview after one run against a live cluster. |
| `awesome-docs` | improve | Useful and distinct from `document`, but the automatic commits should become offers now that the skill loads from a plain request. |
| `aws` | improve | The checklists are sound, but the name says "aws" and the body is edge plus Organizations; either widen it or rename it at the next major. |
| `aws-profile` | improve | Nothing else in the handbook does this, but half its file paths (VS Code) need the correction above before it can be trusted. |
| `azure` | improve | Identity and RBAC are good; the MC_ tagging example is the one part that is wrong today. |
| `backup-dr` | keep | Short, gated and current on 1.18; move the pin together with the Restic note. |
| `chaos` | keep | After the pins are refreshed. Scope is clear and it does not overlap a neighbour. |
| `checkov` | keep | Flags are current and the skill no longer installs anything; only the hook pin is behind. |
| `cluster-upgrade` | keep | Matches current EKS behaviour; widen beyond EKS later. |
| `commit` | keep | Small and correct, though it overlaps with what coding agents already do when asked to commit. |
| `compliance` | keep | It is a thin router over `references/compliance.md` and does that job. |
| `composite-actions` | improve | Content is good, the mode list in the frontmatter is behind the body. |
| `datadog` | improve | Broad and useful, but the body, the argument hint and the reference list different sets of modes. |
| `debug` | keep | It is the router for unclear symptoms; value grows with better handoffs. |
| `document` | improve | Sound and short (86 lines), but the site recommendation will be wrong within five months. |
| `dora` | improve | Correct for what it defines, one model behind the source it is named after. |
| `dynatrace` | improve | Deployment and Terraform parts hold; the MCP-driven part was written for a server that no longer exists and is only patched here. |
| `finops` | keep | Small, points at a tested example, and its description was the only one of the five that already had triggers. |
| `fluxcd` | merge | Into gitops: the body repeats gitops's debug list, audit bootstrap and API table, and the two descriptions compete for the same Flux triggers while each costs listing budget. Keep the name as a thin alias if the typed command must stay. |
| `gateway-api` | keep | Current with every tool it pins and the most complete skill of the five. |
| `github-actions` | keep | / improve: solid core, three common tasks missing. |
| `gitops` | improve | It is the core skill of the domain, but the Argo CD half is four commands and a table, and the audit ignores Argo CD. |
| `helmchart` | improve | Most complete of the six, but written for Helm 3; Helm 4 is the current major. |
| `incident-response` | keep | (Preview). The `incident` and `postmortem` modes of `product` cover the same two outputs; point them here for a live incident, or merge them into this skill when it leaves Preview. |
| `karpenter` | improve | The generate, review, plan and migrate modes are sound on the v1 API, but audit mode leans on an annotation upstream does not have and upgrade mode predates the 1.x upgrade guide. |
| `keda` | improve | The SKILL.md body matches 2.21, but its reference still shows a field removed in 2.12 and 2.14-era pins. |
| `kingfisher` | improve | Safe as written, nine minor releases behind on features. |
| `kubernetes` | improve | Core is sound and current; debug mode stops at the four classic pod states. |
| `kubescape` | keep | Current with the latest CLI, clear boundary with the operator, gates on every write. |
| `kubescape-operator` | keep | The most carefully versioned skill of the five. |
| `kyverno` | improve | API version and fields are current; the migration mode predates the 1.20 removal. |
| `linkerd` | improve | Thinnest of the six (83 lines, no wizard, no modes); accurate after this pass but covers diagnosis only. |
| `linux` | keep | Name undersells it (half is cloud networking: lb, vpc, security-groups), which overlaps aws and azure. |
| `mcp` | improve | The create, review and debug modes are short and usable; configure-aws is two thirds of the file and overlaps aws-profile, so it could move there. |
| `observability` | improve | It is the default entry for metrics and alerts and the content is sound, but SLO alerts and alert debugging are thinner than what users ask for. |
| `opa` | improve | The Conftest workflow is right; Rego v1 as the default and Gatekeeper are the gaps. |
| `openshift` | keep | After the version examples are refreshed. Scope is correctly limited to what differs from plain Kubernetes. |
| `pr-review` | improve | The rubric is sound; the version table is the part that ages. |
| `preflight` | improve | The broadest entry point, but it does not know the two stacks added in 2.0.0. |
| `product` | keep | For 2.0.0; when `incident-response` leaves Preview, merge the `incident` and `postmortem` modes into it. |
| `progressive-delivery` | keep | Current with its tool and consistent with its reference. |
| `renovate` | improve | Sound config, but detection misses the GitOps managers and the pre-commit hook it writes goes stale. |
| `runtime-security` | improve | It works at the pinned version, but the pin is held back by a values file using removed keys, and the reference is only loaded in `debug` mode. |
| `secrets` | keep | APIs are current and the rotation runbook now has a confirmation gate. |
| `self-improve` | improve | The learnings log (init, log, recall, promote, revoke) is solid; the "Proactive Agent Protocols" half (WAL, VFM, ADL, heartbeat) is a second product in the same 511-line file and is what the security review flagged: move it to the reference or its own opt-in skill. |
| `setup-agents` | keep | A 37-line router into mode-specific references is the right shape; the work is in the references. |
| `start` | keep | It is read-only, ends with an offer, and is the right entry point for auto-discovery. |
| `supply-chain` | improve | Fix the three SHAs before the release; the rest is sound. |
| `terraform` | improve | At 95 lines it is the thinnest skill in the domain and predates the config-driven state features. |
| `token-optimizer` | improve | Careful and honest about what is unverified, but at 697 lines it is the longest skill here: move `doctor`, `benchmark` and `remove` detail into `references/token-optimizer.md`. |
| `triage` | keep | Careful and well gated; the hooks default is the one open design question. |
| `trivy` | improve | The skill is sound, but its reference carries a `k8s` syntax that no longer works and two pins a release or more behind. |
| `zizmor` | improve | Accurate for 1.29, four releases behind on audits. |

## Corrected after the notes were written

The notes below were written before these were fixed. Where a block lists one of them under "Out of date, not changed", it is corrected in 2.0.0:

- `supply-chain`: three action pins pointed at commits that do not exist or belong to another tag. They now carry the commit each tag resolves to (cosign-installer v3.8.1, trivy-action v0.30.0, sbom-action v0.20.0).
- `references/pr-review.md`: `autoscaling/v2beta1` was removed in Kubernetes 1.25, not 1.26.
- `references/kyverno.md`: Kyverno v1.20 no longer executes legacy `ClusterPolicy`; two lines said it still works.
- `references/keda.md`: `metricName` removed from two Prometheus triggers (KEDA dropped it in v2.12.0).
- `karpenter`: `helm repo update` removed from the upgrade step, since the chart is OCI.
- `awesome-docs`: the three commit steps are offers the user accepts, not commits the skill makes by itself.
- `references/trivy.md`: `trivy k8s` commands use the current `--report` and `--include-namespaces` flags.
- `references/runtime-security.md`: the Falcosidekick row names the chart value that enables it.
- Flux notification manifests are `notification.toolkit.fluxcd.io/v1` (Flux 2.10 and later).
- `references/linkerd.md`, `references/linux-networking.md`, `references/chaos.md`, `references/dynatrace.md` and `references/agent-self-improve.md`: one corrected line each, named in the 2.0.0 changelog.

## Added after the review

The same day, after the notes below were written, each group made three more passes over its skills: new sections for recent tool features, a version pass, and corner cases. The blocks below still describe the state before those passes, so where a block says "Worth adding" or "Out of date, not changed", check this section first.

**What the passes added**

- New sections in 16 skills: `trivy` (VEX), `observability` (multiwindow burn-rate rules in `slo`), `chaos` (stopping a running experiment), `github-actions` (keyless Google Cloud login, the checkout v7 fork warning), `zizmor` (root-aware collection, `dangerous-checkout`), `kubernetes` (`kubectl debug`), `helmchart` (Helm 4, `--dry-run=server`), `terraform` (`moved`, `import`, `removed`), `gitops` (fields Flux 2.10 dropped), `karpenter` (the `karpenter-crd` chart), `backup-dr` (Restic before Velero 1.19), `mcp` (Streamable HTTP), `azure` (a failed federated login), `kyverno` (legacy policies on 1.20), `opa` (Rego v0 to v1), `document` (OpenAPI 3.2, Zensical).
- Corner cases in 54 of the 60 skills, about 280 rows. Sources are the vendor's documentation or source at the version each skill names, or a local reproduction. None was run against a live cluster, cloud account or CI system.
- Four Preview commands: `dockerfile`, `gitlab-ci`, `cert-manager`, `dev-setup`.
- A plain `gh` and `git` path in `triage`, and plain commands beside every step that ran a bundled script, so the directory editions run no script.

**Rows that rest on inference, not a quoted vendor line**

- `kubernetes`: the ReplicaSet event when Pod Security `enforce` rejects a pod, and the pod admitted only because a LimitRange injects a CPU limit.
- `gitops`: "a controller can no longer create ServiceAccount tokens" (the Flux 2.10 notes give the RBAC change, not the symptom).
- `fluxcd`: the Flux 2.9.0 floor for `flux migrate -f . --dry-run` comes from the vendored script's comment.
- `linkerd`: the purpose of `linkerd check --pre` (only the flag name is confirmed).
- `checkov`: what the CLI does with a severity filter and no API key (the row states the documented requirement only).
- `kubescape`: all six rows are from flag help text at v4.0.21, read and not measured.
- `runtime-security`: the Falco override and exception YAML follows the documented syntax and was not loaded by a Falco binary.
- `helmchart`: the `lookup` and subchart-schema pages are marked as not yet updated for Helm 4.
- `aws`, `azure`: a few "what you see" cells describe the situation because the vendor page quotes no error.
- `kingfisher`: `--redact` after a provider subcommand follows the position the docs use for `--format`.
- `zizmor`: what `--fix` shows offline or on a remote input (the docs say only that the fix is not supported there).
- `opa`: that rules stop matching under `--combine`, and that data reaches a policy only through `--data`.
- `compliance`: that external modules are not downloaded by default, and that skip comments are ignored in a plan scan without the enrichment flag.
- `backup-dr`: that load balancers lose their targets when NodePorts are reassigned on restore.
- `openshift`: all rows are from the OKD 5 documentation; Red Hat's OpenShift Container Platform pages refuse automated fetches.
- `gcp`, `aws-profile`, `dynatrace`, `chaos`, `renovate`, `progressive-delivery`: several "what you see" cells state the consequence of a documented rule, not a quoted error.
- `self-improve`, `ai-governance`: double capture and double evaluation with the `platform-guardrails` plugin come from the skills' own text, not from a run with both wirings active.
- `supply-chain`: whether the Kyverno `ImageValidatingPolicy` verifies Cosign v3 bundle-format signatures needs a cluster.

**Release notes that were skimmed, not read in full**

- `actions/setup-node`, `actions/setup-python`, `actions/upload-artifact` and `hashicorp/setup-terraform` in the `references/pr-review.md` table: breaking-change headings of the major releases only.
- Chaos Mesh 2.7.0 to 2.8.9: v2.7.4 and v2.8.3 to v2.8.8 were not read. The example values file renders on 2.8.9.
- `awslabs.aws-documentation-mcp-server` 0.1.3 to 1.1.24: aligned with the example's pin; notes not read.
- pre-commit-terraform v1.96.1 to v1.110.0: v1.97 to v1.99.4 were not on the page read.

**Pins left alone, because an example or a test holds the same pin**

| Pin | Latest seen | Where the pin is held |
|---|---|---|
| Karpenter 1.12.1 | 1.15.4 | `examples/karpenter/README.md` |
| KEDA 2.14.0, HTTP add-on 0.9.0 | 2.21.1, 0.16.0 | `examples/keda/README.md` |
| Litmus chart 3.9.0 | 3.30.0 | `examples/chaos/README.md` |
| Velero chart 12.2.1 | Velero 1.19.0 has breaking changes | `examples/backup-dr` |
| Dynatrace Operator chart 1.11.0 | 1.11.1 | `examples/dynatrace` |
| Kingfisher v2.13.0 and its image digest | v2.22.0 | `tests/kingfisher-hook.sh` |
| zizmor v1.29.0, zizmor-action v0.6.2 | v1.33.1 | `.github/workflows/zizmor.yml` cites the pair |
| Falco chart 8.0.5 | 9.2.2 | the newest that renders the example values |
| `actions/checkout` v4.1.1 and v4.2.2 in six guides | v7.0.1 | `examples/github-actions/README.md` and 15 example files |
| `actions/github-script` v7 | v9.0.0 | `examples/github-actions/README.md` |
| Checkov pre-commit `rev: 3.2.451` | 3.4.14 | `examples/compliance/.pre-commit-checkov.yaml` |
| `awslabs.eks-mcp-server` 0.1.31 | 0.2.6 | six example files |
| OpenCost chart 2.5.33 | 2.5.36 | the example says upgrades are an explicit pull request |
| `amannn/action-semantic-pull-request` v5.5.3 (a tag, not a SHA) | v6.1.4 | `examples/conventional-commits/README.md` |
| CRDs-catalog commit `63669a57` | `d2e317b7` | `.github/workflows/validate.yml`, three examples |
| Flux v2.9 in the Gateway API and Flagger guides | v2.10.2 | `examples/fluxcd/basic-monorepo`, needs a live test |
| OpenShift `stable-4.15` examples | 4.22.25 and 5.0.4 | release notes could not be read (403) |
| Copilot CLI 1.0.59, Claude Code 2.1.236, VS Code 1.137.0 in `token-optimizer` | 1.0.125, 2.1.346, 1.150.0 | a dated probe matrix under `examples/token-optimizer` |

**Defects found and not fixed**

- `examples/backup-dr`: the README says chart 12.2.1 and plugin 1.14.3, the HelmRelease pins 12.2.3 and v1.14.4.
- `awslabs.cloudwatch-mcp-server`: the guide says 0.2.1, the examples say 0.1.4.
- `references/finops.md` says "verified against `infracost/actions/diff` v4.2.0"; the example pins v5.0.1.
- `examples/kubernetes/namespace-baseline.yaml` enforces `restricted`; the Kubernetes docs start at `enforce: baseline` with `audit` and `warn` at `restricted`. The scaffold and the example should change together.
- `examples/fluxcd/image-automation/git-based` still uses `image.toolkit.fluxcd.io/v1beta1` and `v1beta2`.
- `plugins/platform-guardrails/hooks/hooks.json` sets `"timeout": 10` on its SessionEnd hook. Claude Code's hooks reference says a plugin hook's timeout does not raise the 1.5-second SessionEnd budget. Not tested live.
- `token-optimizer` caps Copilot CLI at `audit` because the `preToolUse` payload carried no worker identity. GitHub's hooks reference now documents `agentId`, `agentType` and `parentAgentId`. Lifting the cap needs a change to `examples/token-optimizer/optimize.sh` and a live test.
- `references/mcp.md` mixes SDK 1.x and 2.x examples.
- `references/linkerd.md` describes the `SECURED` column as "yes/no"; Linkerd prints a check mark for a secured edge.
- `references/pr-review.md:403` shows an `nginx` digest that was not checked against the registry.
- `github-mcp-server` is pinned by tag, not digest, in `references/setup-agents-schemas.md` and `assets/mcp/claude-mcp.json.tmpl`.
- **Renovate coverage, deferred:** three groups of pins in the Markdown docs are still not seen by Renovate: `helm install --version` flags, pre-commit `rev:` lines inside Markdown, and tag-only images and tool versions in fenced code (about 65 lines). Each needs a `# renovate:` annotation inside the code block, which grows the shipped plugins, and one directory plugin is already at its size gate. Digest-pinned images, SHA-pinned `uses:` and annotated pins are covered. `assets/mcp/claude-mcp.json.tmpl` is JSON and cannot carry an annotation.
- No corner cases yet in `triage` and the router, and none added to the four Preview commands written the same day (`dockerfile`, `gitlab-ci`, `cert-manager`, `dev-setup`), which carry their own troubleshooting tables.

### Second review of the final tree

Three reviewers read the built tree on 2026-12-12 without the authors' notes: one tried to get each directory plugin refused, one checked the 2.0.0 changelog against the files, one read `triage` and the four new Preview skills as a practitioner. What they found was fixed before the release commit (package runners and install commands in the directory editions, settings no skill reads, rows in `start` for skills the directory does not carry, closing steps that logged a learning without asking, three stale action pins, two changelog sentences). What they could not settle stays open:

- **`triage`, plain path:** `gh pr checks` exit status when checks are pending or absent is not in the gh 2.46.0 help; `FETCH_HEAD` can be rewritten by an editor's background fetch between two steps (it fails safe: the run restarts); a fork-only clone makes the skill ask which repository the pull request lives in, because `gh pr view --json` has no base-repository field in gh 2.46.0, and that branch was not run on a real fork.
- **`triage`, helper path:** the helper commits and pushes with git hooks disabled. It is disclosed in the plan the user agrees to and the general rule is now worded about the agent's own git commands, but the behaviour is unchanged.
- **`gitlab-ci`:** `stuck_pending_no_matching_runners` and the one-hour drop, `include:integrity`, `cache:unprotect`, the 50-job `needs` limit, "Masked and hidden", the fork merge request statements and the `glab` lint URL were written from documentation and not re-fetched by the reviewer.
- **`cert-manager`:** `rotationPolicy: Always` as the default since v1.18.0, the 1 to 32 hour retry, the `cmctl renew` flags, and "delete that Order" in the skill against "deleting the latest CertificateRequest is the documented last resort" in the guide.
- **`dev-setup`:** the dev container base image digest, the terraform Feature 1.5.1 options and the `kind` flags (`kind` was not installed where the review ran). The node Feature's `nvmVersion` is left at its default in the example; the rule beside it now says so.
- **`dockerfile`:** the `alpine:3.21` digest; the debug table gives an architecture mismatch as the only cause of `exec format error`, and a script with no shebang or with CRLF line endings is another.
- **Directory listing:** `argument-hint` is the one frontmatter key whose acceptance is not confirmed; `platform-security` is at 472 KiB of the 480 KiB the local gate allows; the report paragraph in every skill names `gh issue create`, which the reviewer judged unlikely to cause a refusal.
- **`mcp`:** AWS's installation page for its MCP servers (https://awslabs.github.io/mcp/installation) shows only package-runner and Docker configs and names no installed entry point, so the directory edition's config uses the placeholder `YOUR_INSTALLED_SERVER_COMMAND`. In the full plugin, the marked VS Code blocks still show the `mcpServers` key for `.vscode/mcp.json` while the plain text sends the reader to VS Code's reference for the key.
- **Guides against examples:** for `cosign-installer`, `sbom-action`, `checkov-action`, `configure-aws-credentials`, `setup-node` and `codeql-action` the guides are one or two patch releases ahead of the examples until Renovate raises the examples.

### Third review of the pull request

Five reviewers read pull request #294 at f01d0e2: one tried to get each directory plugin refused, two checked the skills' technical claims against upstream sources (every action pin they checked resolves to its tag), one reviewed the scripts, tests and workflows in a clone and ran the release flow end to end, and one checked release readiness and the changelog. What they found was fixed before the next commit: steps that changed a cluster, a host or a monitor, cloned a repository or ran an online scan with the user's token without asking; the Renovate validator in the generated workflow (`npx` replaced by the image pinned by digest); a recipe that skipped a git hook; a Falco upgrade that dropped the first values file; five wrong details (Kyverno `hostNetwork`, the ESO `v1beta1` wording, the Flux CLI version for `flux migrate -f`, `ingress2gateway print`, a PromQL check); the README's hook and script statements; two breaking changes missing from the changelog. The shared ask-first sentence in every skill now says "before each step" and names deleting and host changes. The directory editions drop `argument-hint`. Left open:

- `scripts/build-directory-plugins.sh` removes marker pairs even inside a code fence and does not match CRLF line endings; it ships every guide a source skill names, including one named only inside a removed block. `tests/directory-plugins.sh` fails, loudly, when the checkout path has a space. `scripts/build-commands.sh` lists skills from disk while the directory build lists them from git, so a local draft skill fails only one of them.
- The website is built only on push to `main`; `docusaurus.config.js` ignores broken links.
- A final self-review closed more ask-first gaps (checkov, the Helm dependency build in kubescape, helmchart and preflight, the preflight dry run, runtime-security, gitops, zizmor). Still open: `examples/compliance/checkov-terraform-plan.sh` (full plugin only) runs `terraform init` and appends to `.gitignore` without a prompt, while the skill now asks first; the pre-commit hook and `.checkov.yaml` profiles that checkov scaffolds turn on `download-external-modules` for every later scan.
- `aws-profile` (full plugin only) uses `~/.vscode/mcp.json` as the `global` target in its `status` and `switch` modes; VS Code reads user servers from the user-profile `mcp.json`. Pointing it there means writing in the user's home directory, so the choice (write there after a yes, or print the change) is left for the next release.
- Doubts the content reviewers could not settle: the `oc adm upgrade recommend --version` flag, the Conftest and Regal image digests, `opa check --v0-v1`, the renamed Kubescape rules R1000 and R1015, Falco chart 9.x and `falco.grpc`, `ttlSecondsAfterFinished` on Argo CD hook Jobs, the AWS WAF rate-rule lag, the `$/` action syntax on GitHub Enterprise Server, and `litmus` chart 3.9.0 still being in the Helm index.

## Kubernetes: workloads and clusters

### kubernetes
- **Latest checked:** Kubernetes v1.37.4 (https://github.com/kubernetes/kubernetes/releases/tag/v1.37.4, via `gh api repos/kubernetes/kubernetes/releases/latest`).
- **Aligned in this pass:** nothing needed; every apiVersion in the body is GA (`policy/v1`, `autoscaling/v2`, `networking.k8s.io/v1`, `rbac.authorization.k8s.io/v1`, `apps/v1`).
- **Out of date, not changed:** hardening-gaps table (line 394) says `runAsRoot: true`, which is not a securityContext field (the body itself uses `runAsUser` / `runAsNonRoot`); the Pod v1 API page was too long for the fetch, so not verified and left. `busybox:1.36.1@sha256:...` is a pin Renovate owns.
- **Worth adding:** (1) ephemeral debug containers for distroless or crash-looping pods and for nodes; (2) Pod Security Admission namespace labels in the baseline scaffold (the openshift skill covers PSA, this one does not); (3) "Service has no traffic" debug: selector mismatch, readiness, NetworkPolicy blocking.
- **Verdict:** improve. Core is sound and current; debug mode stops at the four classic pod states.

### debug
- **Latest checked:** kubectl reference for v1.37 (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_rollout/kubectl_rollout_history/).
- **Aligned in this pass:** timeline step 4 used `kubectl rollout history deployment -A`; the command has no `-A`/`--all-namespaces` flag and `2>/dev/null` hid the error. Now one Deployment per call, after the ReplicaSet listing.
- **Out of date, not changed:** timeline step 6 covers Flux only (`flux get all -A`); an Argo CD equivalent would be a new example. Layer list names a command for Argo CD and Google Cloud only; the other seven layers have a dedicated skill but no pointer (restructuring).
- **Worth adding:** (1) a layer-to-skill routing table so the classification ends in a handoff; (2) a "what changed outside the cluster" step (cloud audit trail, CI deploy history) in timeline mode; (3) Argo CD application history in timeline step 6.
- **Verdict:** keep as is. It is the router for unclear symptoms; value grows with better handoffs.

### helmchart
- **Latest checked:** Helm v4.3.3 (https://helm.sh/docs/helm/helm_upgrade/); helm-diff v3.15.16, kubeconform v0.8.0, chart-testing v3.15.0 (all `gh api .../releases/latest`).
- **Aligned in this pass:** lint Step 4 used `kubectl version --short`; that flag no longer exists (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_version/) and the `|| echo "1.30.0"` fallback could never fire behind the pipe. Replaced with `kubectl version -o json | jq .serverVersion.gitVersion` (form already used in skills/kubescape), fallback kept.
- **Out of date, not changed:** upgrade Step 4 uses bare `helm upgrade --dry-run`; Helm 4.3.3 documents `--dry-run` as `none|client|server` with the bare flag as "unset", and `--dry-run=server` is the stronger check (needs a live test). `--atomic` is gone in Helm 4 (`--rollback-on-failure`); the skill does not use it. Pins left: fallback `1.30.0`, `busybox:1.36`, CRDs-catalog commit. Schema mode says draft-07 but asks for `$defs`. Interview defaults the Ingress class to nginx although the gateway-api skill treats ingress-nginx as retired. `helm repo add` in security mode writes to the user's Helm config with no question.
- **Worth adding:** (1) publish flow: package, push to an OCI registry, sign, with a handoff to supply-chain; (2) Gateway API HTTPRoute as an alternative to Ingress in the create interview; (3) template unit tests (helm-unittest) next to `helm test` hooks, and a Helm 3 to 4 migration note.
- **Verdict:** improve. Most complete of the six, but written for Helm 3; Helm 4 is the current major.

### openshift
- **Latest checked:** OKD 5.0.0-okd-scos.10 and OpenShift GitOps operator v1.20.0 (`gh api repos/okd-project/okd/releases/latest`, `repos/redhat-developer/gitops-operator/releases/latest`). OpenShift Container Platform itself not checked: mirror.openshift.com `release.txt` returned 404 and docs.redhat.com 403.
- **Aligned in this pass:** nothing version-related (only handoffs, the examples pointer and two confirmation gates, see report).
- **Out of date, not changed:** upgrade examples use `stable-4.15` and `--to=4.15.3` (example pins, left). The grant `-z argocd-application-controller` with cluster role `system:openshift:scc-review` (gitops mode, "SCC and Argo CD" block; same text in references/openshift.md lines 319 to 320): neither the service account name of the default instance nor the role name could be confirmed against Red Hat docs; needs a live cluster.
- **Worth adding:** (1) OLM debugging: Subscription, CSV and InstallPlan stuck, catalog source unhealthy; (2) steps for a stuck upgrade (ClusterOperator degraded, MachineConfigPool not updating, must-gather), which debug mode names but does not walk through; (3) the Route versus Ingress versus Gateway API decision the wizard promises (only in the reference today).
- **Verdict:** keep as is, after the version examples are refreshed. Scope is correctly limited to what differs from plain Kubernetes.

### linux
- **Latest checked:** Linux kernel networking sysctl docs (https://docs.kernel.org/networking/ip-sysctl.html) and Kubernetes sysctl task page, current to v1.37 (https://kubernetes.io/docs/tasks/administer-cluster/sysctl-cluster/). No single release applies.
- **Aligned in this pass:** `net.core.somaxconn` comment said the default is 128; it is 4096 since Linux 5.4. The pod-level sysctl sentence called `net.ipv4.tcp_tw_reuse` a safe sysctl and tied safe sysctls to the unsafe allowance; it is not in the safe set, safe ones are on by default, unsafe ones need the kubelet `--allowed-unsafe-sysctls`.
- **Out of date, not changed:** references/linux-networking.md line 104 still says "default 128" (not my file). `net.ipv4.tcp_tw_reuse = 1` in the tuning block: kernel default is now 2 (loopback only), a value choice. cgroups step 3 leads with `docker inspect`; containerd nodes need the `crictl` line. `argument-hint` lists 8 topics, the wizard 11 (systemd, cgroups, kernel missing); frontmatter key not to be changed here.
- **Worth adding:** (1) TLS and certificate checks (expiry, chain, SNI) in network mode: a frequent cause of "cannot connect" that the ladder skips; (2) packet-level evidence: capture, conntrack table full, MTU mismatch; (3) pressure metrics (PSI) and reading `memory.events` and `cpu.stat` trends.
- **Verdict:** keep as is. Name undersells it (half is cloud networking: lb, vpc, security-groups), which overlaps aws and azure.

### linkerd
- **Latest checked:** Linkerd 2.20 (stable line, announced 2026-06-23) and edge-26.12.3 (https://linkerd.io/releases/, `gh api repos/linkerd/linkerd2/releases/latest`).
- **Aligned in this pass:** `linkerd check --multicluster` replaced with `linkerd multicluster check`: `check` has no such flag (https://linkerd.io/2-edge/reference/cli/check/, https://linkerd.io/2-edge/reference/cli/multicluster/). `linkerd viz edges` validation said `tls: true`; the output has a `SECURED` column marked `√` (https://linkerd.io/2-edge/tasks/validating-your-traffic/; `tls=true` is `tap` output).
- **Out of date, not changed:** references/linkerd.md line 496 still has `linkerd check --multicluster` (not my file). "`linkerd multicluster gateways` must show `ALIVE: true`" and "port 4143": the CLI page shows no output columns or ports; needs a live test.
- **Worth adding:** (1) install and upgrade (CRDs then control plane, trust anchor and issuer rotation): the skill is debug-only; (2) authoring authorization policy (default deny, Server, AuthorizationPolicy, MeshTLSAuthentication) with a worked example; (3) a wizard and modes like its neighbours, plus handoffs to gateway-api and progressive-delivery, which already point here.
- **Verdict:** improve. Thinnest of the six (83 lines, no wizard, no modes); accurate after this pass but covers diagnosis only.

## Kubernetes: scaling, ingress, upgrades and backup

### karpenter
- **Latest checked:** Karpenter v1.15.4 (https://github.com/aws/karpenter-provider-aws/releases/tag/v1.15.4; core kubernetes-sigs/karpenter v1.15.2); upgrade guide https://karpenter.sh/docs/upgrading/upgrade-guide/ (read from the repo source `website/content/en/docs/upgrading/upgrade-guide.md`).
- **Aligned in this pass:** `kubectl run --serviceaccount` was removed in kubectl 1.24 (https://github.com/kubernetes/kubernetes/pull/108820), replaced with `--overrides` (https://kubernetes.io/docs/reference/kubectl/generated/kubectl_run/). The audit filter `reason=TriggeredScaleUp` is a Cluster Autoscaler event that Karpenter never emits; changed to `reason=Nominated` (https://github.com/kubernetes-sigs/karpenter/blob/main/pkg/events/reason.go).
- **Out of date, not changed:** (a) the node annotation `karpenter.sh/disruption-reason` (debug table, audit Layer 2 and its mapping table, references/karpenter.md:1211) is not in upstream main by code search, and its jsonpath lacks `.metadata`: three places plus the reference, needs a live test. (b) Upgrade mode treats Provisioner to NodePool as the v0.x to v1.x step; upstream is 0.32.x (alpha to v1beta1), then 1.0 (conversion webhooks), then 1.1 drops v1beta1: a rewrite. (c) `helm repo update` in upgrade step 4 contradicts "OCI, not a Helm repo" (fix cap reached). (d) Wizard example versions 1.29 to 1.31 are old; Kubernetes is at 1.37.
- **Worth adding:** (1) CRD upgrades with the separate `karpenter-crd` chart: upgrading the main chart never updates CRDs (upgrade guide, "CRD Upgrades"). (2) Node Auto Repair, which 1.15 made a voluntary disruption method under budgets with reason `Unhealthy`, and static NodePools. (3) The `karpenter.sh/disruption-cost` pod annotation; 1.15 deprecates steering consolidation with `pod-deletion-cost`.
- **Verdict:** improve: the generate, review, plan and migrate modes are sound on the v1 API, but audit mode leans on an annotation upstream does not have and upgrade mode predates the 1.x upgrade guide.

### keda
- **Latest checked:** KEDA v2.21.1 (https://github.com/kedacore/keda/releases/tag/v2.21.1; changelog https://github.com/kedacore/keda/blob/main/CHANGELOG.md); HTTP add-on v0.16.1 (https://github.com/kedacore/http-add-on/releases/tag/v0.16.1).
- **Aligned in this pass:** nothing needed in SKILL.md: `keda.sh/v1alpha1`, `podIdentity.provider: aws` and the activation fields are current.
- **Out of date, not changed:** all in references/keda.md, which this agent does not own: `metricName` in Prometheus trigger metadata (lines 128, 376) was removed in v2.12.0 (changelog, #4899); install pins `--version 2.14.0` and HTTP add-on `0.9.0` are seven minors behind (pins); line 297 still lists the `aws-eks` identity provider, not verified against 2.21.
- **Worth adding:** (1) Pausing a ScaledObject for maintenance or an incident; the reference has no mention of pausing. (2) An install or upgrade mode for KEDA itself; cluster-upgrade sends people to the compatibility matrix and no skill covers the upgrade. (3) A no-argument interactive path and KEDA's own metrics and alerts for scaler errors, as the newer skills have.
- **Verdict:** improve: the SKILL.md body matches 2.21, but its reference still shows a field removed in 2.12 and 2.14-era pins.

### gateway-api
- **Latest checked:** Gateway API v1.7.0 (https://github.com/kubernetes-sigs/gateway-api/releases/tag/v1.7.0; repo held on v1.6.x by design), Envoy Gateway v1.10.1 (https://github.com/envoyproxy/gateway/releases/tag/v1.10.1), ingress2gateway v1.2.0 (https://github.com/kubernetes-sigs/ingress2gateway/releases/tag/v1.2.0), cert-manager v1.21.3.
- **Aligned in this pass:** nothing needed. Verified `config.gatewayAPI.enabled` is the current cert-manager spelling (https://cert-manager.io/docs/usage/gateway/) and that `--emitter`, `--providers` and `--allow-experimental-gw-api` exist in ingress2gateway v1.2.0 (`cmd/print.go`).
- **Out of date, not changed:** references/gateway-api.md says verified against cert-manager v1.21.2; latest is v1.21.3 (a patch, and a pin). Gateway API v1.7.0 is not adopted on purpose: Envoy Gateway v1.10 is built against v1.6.1.
- **Worth adding:** (1) A handoff to `argocd` for clusters delivered by Argo CD; the boundary table in references/gateway-api.md:46-47 names only gitops and linkerd, and the description no longer carries handoffs. (2) ListenerSet for per-team listeners and certificates (cert-manager now has `gatewayAPI.enableListenerSet`), which would ease the one-listener-per-hostname shared Gateway. (3) An upgrade mode for the CRDs and controller, for the day Envoy Gateway lists Gateway API v1.7; today only the "bad CRD upgrade" rollback row exists.
- **Verdict:** keep as is: current with every tool it pins and the most complete skill of the five.

### cluster-upgrade
- **Latest checked:** Kubernetes v1.37.4 (https://github.com/kubernetes/kubernetes/releases/tag/v1.37.4); pluto v5.24.7 (https://github.com/FairwindsOps/pluto/releases/tag/v5.24.7); EKS version rollback in the AWS user guide source (github.com/awsdocs/amazon-eks-user-guide, `latest/ug/clusters/rollback-cluster.adoc`).
- **Aligned in this pass:** nothing needed. The rollback rules in the skill (7 days, one minor version, in-place upgrades only, `ROLLBACK_READINESS` insights, `--force` bypasses insights only) match the AWS guide.
- **Out of date, not changed:** none found in SKILL.md. Version examples in the reference (1.31 to 1.33, `k8s=v1.34.0`) are illustrative.
- **Worth adding:** (1) AKS and GKE paths: the first question offers them, but scans, add-ons, rotation and rollback are EKS only; GKE could hand off to `gcp` (release channels, node pools). (2) An `argocd` row beside gitops in the reference's ownership table for releases that fail after the upgrade. (3) EKS Auto Mode rollback, which AWS documents on its own page (`rollback-automode.adoc`).
- **Verdict:** keep as is: matches current EKS behaviour; widen beyond EKS later.

### backup-dr
- **Latest checked:** Velero v1.19.0 (https://github.com/vmware-tanzu/velero/releases/tag/v1.19.0); velero-plugin-for-aws v1.14.5 (https://github.com/vmware-tanzu/velero-plugin-for-aws/releases/tag/v1.14.5).
- **Aligned in this pass:** no API change needed. The `drill` row no longer tells the agent to run the restore script itself, which contradicted the skill's own "never run a restore" rule.
- **Out of date, not changed:** pins in examples/backup-dr/velero/helmrelease.yaml: chart 12.2.3 (Velero 1.18.2) and plugin v1.14.4, one minor and one patch behind (Renovate owns them).
- **Worth adding:** (1) A Velero 1.19 upgrade note before the pin moves: the Restic path is removed, restores from Restic-path backups fail validation and those backups stop syncing (1.19 release notes, "Breaking Changes"). (2) Volume data that must leave the region or account; the reference has nothing on cross-region copies or snapshot data movement, so the `dr` mode covers same-region recovery only. (3) Backup failure alerting, and a handoff to `incident-response` when the restore happens during a live outage.
- **Verdict:** keep as is: short, gated and current on 1.18; move the pin together with the Restic note.

## GitOps and infrastructure as code

### fluxcd
- **Latest checked:** Flux v2.10.2 (https://github.com/fluxcd/flux2/releases/tag/v2.10.2); Flux Operator v0.65.0 (https://github.com/controlplaneio-fluxcd/flux-operator/releases/tag/v0.65.0).
- **Aligned in this pass:** apiVersion table: Provider and Alert are `notification.toolkit.fluxcd.io/v1` on Flux 2.10+, `v1beta3` before (source: https://github.com/fluxcd/flux2/releases/tag/v2.10.0, "Alert and Provider APIs are promoted to v1"). Step 1 table now routes Argo CD input to `argocd`.
- **Out of date, not changed:** `references/fluxcd.md`, `references/fluxcd-notifications.md` and `references/fluxcd-migration.md` still give `v1beta3` for Provider and Alert, and none mentions the 2.10 conversion (drops `Alert.spec.summary`, `Provider.spec.interval`): not my files. The version note "Flux Operator (v2.7+)" mixes Flux and operator versions (operator is 0.x): needs rewording against the operator docs. Workflow numbers here (1 to 5) do not match `gitops` (1, 1b, 2, 3, 4, 5): renumbering is restructuring.
- **Worth adding:** (1) the Flux 2.10 upgrade path: migrate Alert and Provider to `v1`, hardened controller RBAC, `FluxStorage` gate rescanning every ImageRepository; (2) image automation debug (ImageRepository, ImagePolicy, ImageUpdateAutomation), which no workflow covers; (3) an install path for FluxInstance, since the skill only debugs and audits.
- **Verdict:** merge into gitops: the body repeats gitops's debug list, audit bootstrap and API table, and the two descriptions compete for the same Flux triggers while each costs listing budget. Keep the name as a thin alias if the typed command must stay.

### gitops
- **Latest checked:** Flux v2.10.2 (https://github.com/fluxcd/flux2/releases/tag/v2.10.2); Argo CD v3.6.6 (https://github.com/argoproj/argo-cd/releases/tag/v3.6.6).
- **Aligned in this pass:** two Argo CD rows corrected from `references/argocd.md` (health exclusion is `argocd.argoproj.io/ignore-healthcheck`; waves between child Applications need the `argoproj.io/Application` health check restored); handoff to `argocd debug`; Provider and Alert `v1` on Flux 2.10+ in the Phase 3 table (source as for fluxcd); confirmation gate on the Validation and Rollback commands.
- **Out of date, not changed:** audit scripts are vendored from `fluxcd/agent-skills` v0.2.0, latest is v0.5.0 (https://github.com/fluxcd/agent-skills/releases/tag/v0.5.0): a vendored pin under `examples/`, not mine. With a Flux 2.10 CLI the deprecated-API script may now flag `v1beta3` Alerts and Providers: needs a live run. `flux-schema >= 0.10.0` is a floor and still holds (latest v0.18.1).
- **Worth adding:** (1) an Argo CD part of the audit: all six phases are Flux only, yet the skill covers both engines (wildcard AppProject, workloads in `default`, floating `targetRevision`); (2) Phase 3 check for the fields the 2.10 `v1` conversion drops; (3) image automation in the debug workflows.
- **Verdict:** improve: it is the core skill of the domain, but the Argo CD half is four commands and a table, and the audit ignores Argo CD.

### argocd
- **Latest checked:** Argo CD v3.6.6 (https://github.com/argoproj/argo-cd/releases/tag/v3.6.6), the same release `references/argocd.md` says it was checked against.
- **Aligned in this pass:** nothing needed (description only).
- **Out of date, not changed:** none found. The skill is not yet exercised on a live cluster, as its Preview note says.
- **Worth adding:** (1) sync windows, absent from skill and reference; (2) multi-source Applications (`sources`), absent; (3) ApplicationSet progressive sync and Argo CD notifications, absent.
- **Verdict:** keep as is (Preview): current with the release line; lift Preview after one run against a live cluster.

### progressive-delivery
- **Latest checked:** Flagger v1.45.0 (https://github.com/fluxcd/flagger/releases/tag/v1.45.0), the version `references/progressive-delivery.md` was verified against.
- **Aligned in this pass:** nothing needed (description only).
- **Out of date, not changed:** the reference was verified with Flux 2.9; Flux is now 2.10.2 and 2.10 hardens controller RBAC: needs a live test. Modes `install`, `metrics` and `debug` are in the dispatch table but have no section in SKILL.md (they live only in the reference): adding sections is out of scope.
- **Worth adding:** (1) a path for Argo CD users (Argo Rollouts is named once in the reference, no workflow); (2) A/B testing by header and traffic mirroring; (3) alerts when a canary rolls back, and canaries scaled by a KEDA ScaledObject.
- **Verdict:** keep as is: current with its tool and consistent with its reference.

### renovate
- **Latest checked:** Renovate 45.30.3 (https://github.com/renovatebot/renovate/releases/tag/45.30.3); renovatebot/pre-commit-hooks 45.30.3.
- **Aligned in this pass:** the precommit note claimed Renovate updates the hook `rev` by itself; the `pre-commit` manager is disabled by default, so the note now says to enable it with `:enablePreCommit` (source: https://github.com/renovatebot/renovate/blob/main/lib/modules/manager/pre-commit/readme.md). Workflow mode said to check for an existing file after writing it; now before.
- **Out of date, not changed:** `rev: 43.150.0` is two majors behind 45.30.3 (a pin Renovate owns). The generated `renovate.json` does not enable the `pre-commit` manager, so the hook it writes is never updated: a change to generated output. Step 1 names `pip` and `docker` as managers; Renovate has neither (it has `pip_requirements`, `pipenv`, `poetry`, `pep621`, `dockerfile`, `docker-compose`; https://github.com/renovatebot/renovate/tree/main/lib/modules/manager): the rules below use the real names, the table does not. Renovate 45 needs Node 24.22.3+ or 26.13.1+ (https://github.com/renovatebot/renovate/releases/tag/45.0.0); the workflow's `node-version: '24'` with an unpinned `npx renovate` passes today but floats.
- **Worth adding:** (1) the `flux`, `argocd` and `helm-values` managers, which this plugin's GitOps users need and detection omits; (2) `pep621` so a `pyproject.toml` is really covered; (3) a mode that reviews an existing config or explains why no PR was opened.
- **Verdict:** improve: sound config, but detection misses the GitOps managers and the pre-commit hook it writes goes stale.

### terraform
- **Latest checked:** Terraform v1.17.3 (https://github.com/hashicorp/terraform/releases/tag/v1.17.3); tflint v0.66.0; tfsec v1.28.14 (2025-05-02); checkov 3.4.14.
- **Aligned in this pass:** the tfsec note said v1.0+ uses `--severity HIGH`, which contradicted gate 4 and is false: the flag is `--minimum-severity` (`-m`) and there is no `--severity` (source: https://github.com/aquasecurity/tfsec/blob/master/internal/app/tfsec/cmd/flags.go). `-backend=false` was attached to `validate`; it belongs to `terraform init`, as `references/terraform.md` already has it.
- **Out of date, not changed:** gate 4 still leads with tfsec, whose README sends users to Trivy and whose last release is 2025-05 (https://github.com/aquasecurity/tfsec#readme). Making `trivy config` the first choice also touches `references/terraform.md` and the root SKILL.md: not mine.
- **Worth adding:** (1) `moved`, `import` and `removed` blocks in State Impact, which only names `terraform state mv`; (2) reviewing the plan as JSON to list every replace and destroy; (3) OpenTofu and `terraform test`. None is in the skill or its reference.
- **Verdict:** improve: at 95 lines it is the thinnest skill in the domain and predates the config-driven state features.

### commit
- **Latest checked:** Conventional Commits 1.0.0 (https://github.com/conventional-commits/conventionalcommits.org/blob/master/content/v1.0.0/index.md); the specification has no release feed.
- **Aligned in this pass:** nothing needed (description only).
- **Out of date, not changed:** validate mode fails a `!` subject with no `BREAKING CHANGE:` footer; the specification says the footer "MAY be omitted" when `!` is used. `references/conventional-commits.md` states the same stricter rule, so it reads as a house rule and both files would have to change together.
- **Worth adding:** (1) read the repository's own rules first (a commitlint config, the style of recent history, required trailers such as sign-off); (2) a confirmation before `git add` in stage mode when there is only one group; (3) a pointer to the commitlint and PR-title checks the reference already documents.
- **Verdict:** keep as is: small and correct, though it overlaps with what coding agents already do when asked to commit.

## Security: policy, review and supply chain

### pr-review
- **Latest checked:** no single tool. Kubernetes deprecation guide (https://kubernetes.io/docs/reference/using-api/deprecation-guide/), actions/checkout v7.0.1 (https://github.com/actions/checkout/releases/latest), Infracost v0.10.54 (https://github.com/infracost/infracost/releases/latest), Kyverno v1.20.0.
- **Aligned in this pass:** upgrade table said `autoscaling/v2beta1` HPA was removed in 1.26; the guide says 1.25 (`v2beta2` is 1.26). The "`actions/checkout@v2` when `v4` is current" example no longer names a current major (v7 is current).
- **Out of date, not changed:** `references/pr-review.md` line 333 carries the same wrong 1.26 (not my file). The API table stops at 1.26: 1.27 (`storage.k8s.io/v1beta1` CSIStorageCapacity), 1.29 and 1.32 (flowcontrol `v1beta2`, `v1beta3`) are missing; new rows, so left.
- **Worth adding:** (1) read the pull request itself (description, checks, changed files) instead of only a pasted diff, and offer to post the result as one review comment behind a question; (2) Terraform plan JSON as input, so replace and destroy counts come from the plan and not from the diff; (3) a rule that picks modes from the changed file types, so `full` is not the only way to get relevant coverage.
- **Verdict:** improve. The rubric is sound; the version table is the part that ages.

### kyverno
- **Latest checked:** Kyverno v1.20.0, 2026-11-12 (https://github.com/kyverno/kyverno/releases/tag/v1.20.0).
- **Aligned in this pass:** line 12 and migrate step 2 said legacy `ClusterPolicy` "still works" and can run next to the new types. v1.20.0 removed legacy policy execution from the admission, background and reports controllers (PRs #18164, #18187, #18195: "Legacy CRDs stay served ... Nothing acts on them"). Both sentences now say so. `kyverno apply --detailed-results` confirmed present at v1.20.0.
- **Out of date, not changed:** `references/kyverno.md` lines 14 and 805 still say legacy policies work in parallel and migration is "optional until v1.20" (not my file). The migrate workflow compares PolicyReports of old and new policies side by side, which cannot be done on a 1.20 cluster; a 1.20 path is a new section. PR #18164 also says v1.20 rejects legacy policy writes at admission; not stated in the skill.
- **Worth adding:** (1) a path for clusters already on 1.20 that still hold legacy objects: inventory them, convert offline, check with `kyverno apply`, because nothing enforces them any more; (2) writing a PolicyException for the CEL types (named in audit and debug, never shown); (3) a CI mode that runs `kyverno test` on pull requests (the reference has the workflow, no mode exposes it).
- **Verdict:** improve. API version and fields are current; the migration mode predates the 1.20 removal.

### opa
- **Latest checked:** OPA v1.23.2 (https://github.com/open-policy-agent/opa/releases/tag/v1.23.2), Conftest v0.71.1 (https://github.com/open-policy-agent/conftest/releases/tag/v0.71.1), Regal v0.43.0 (https://github.com/open-policy-agent/regal/releases/tag/v0.43.0).
- **Aligned in this pass:** two `import rego.v1` sentences (generate step 3, debug step 3) said the import is required for modern syntax. Conftest v0.60.0 made Rego v1 the default and kept `--rego-version v0` (https://github.com/open-policy-agent/conftest/releases/tag/v0.60.0). `conftest fmt --check` and the `rego-version` default `v1` confirmed in v0.71.1 source.
- **Out of date, not changed:** debug bullet "Partial vs complete rule" still shows the v0 form `deny[msg]`; `references/opa.md` line 14 says "Always include `import rego.v1`" (harmless, redundant from v0.60.0; not my file).
- **Worth adding:** (1) Gatekeeper: the skill only names its `violation` rule, it writes no ConstraintTemplate and no Gatekeeper test; (2) a worked Terraform plan mode (plan JSON into Conftest), the most common Conftest use; (3) moving a v0 policy set to Rego v1 (upstream guide: https://www.openpolicyagent.org/docs/latest/v0-upgrade/).
- **Verdict:** improve. The Conftest workflow is right; Rego v1 as the default and Gatekeeper are the gaps.

### supply-chain
- **Latest checked:** Cosign v3.1.6 (https://github.com/sigstore/cosign/releases/tag/v3.1.6), cosign-installer v4.1.4, Syft v1.57.2, sbom-action v0.24.4, trivy-action v0.36.0, scan-action v7.4.3, slsa-github-generator v2.1.0, build-push-action v7.4.0 (each from `releases/latest`).
- **Aligned in this pass:** nothing changed in the body (every candidate is a pin). Confirmed still valid: `vuln-type` input in trivy-action v0.36.0, `cosign download attestation` in Cosign v3.1.6.
- **Out of date, not changed:** THREE ACTION SHAS ARE WRONG, not just stale: `sigstore/cosign-installer@11086d9f...` (lines 73, 93, "# v3.8.1") and `aquasecurity/trivy-action@18f2135c...` (line 136, "# v0.30.0") return "No commit found" from the GitHub API; `anchore/sbom-action@61119d45...` (line 105, "# v0.20.0") is the commit of v0.17.2. Tags resolve today to cosign-installer v3.8.1 `d7d6bc7722e3daa8354c50bcb52f4837da5e9b6a`, trivy-action v0.30.0 `6c175e9c4083a92bbca2f9724c8a5e33bc2d97a5`, sbom-action v0.20.0 `e11c554f704a0b820cbf8c51673f6945e0731532`. Left because pins are Renovate's and `references/supply-chain.md` lines 49, 91, 131 hold the same values. Also left: all six pins are behind latest; line 247 says `generator_container_slsa3.yml` gives L2 and L3 needs hermetic builds, while upstream titles it "Generation of SLSA3+ provenance for container images" (https://github.com/slsa-framework/slsa-github-generator/blob/v2.1.0/internal/builders/container/README.md), a fix that reaches the mode title, wizard and reference; Cosign v3 defaults to the new bundle format (v3.0.x notes), so sign, verify and the Kyverno check need a live test with cosign-installer v4.
- **Worth adding:** (1) key-based or KMS signing: enforce step 1 asks "keyless or key-based?" and only the keyless policy exists; (2) checking the SBOM and provenance attestations at admission, not only the signature; (3) GitHub's built-in artifact attestations as the lighter alternative to slsa-github-generator (names to be taken from GitHub's docs).
- **Verdict:** improve. Fix the three SHAs before the release; the rest is sound.

### secrets
- **Latest checked:** External Secrets Operator v2.15.0 (https://github.com/external-secrets/external-secrets/releases/tag/v2.15.0), Sealed Secrets v0.41.2 (https://github.com/bitnami-labs/sealed-secrets/releases/tag/v0.41.2).
- **Aligned in this pass:** nothing needed. `external-secrets.io/v1` kept as corrected today; the `force-sync` and `reconcile.external-secrets.io/data-hash` annotations are still in the ESO repository; the key label, 30-day key renewal and backup FAQ anchor are in the Sealed Secrets v0.41.2 README.
- **Out of date, not changed:** line 96 says "ESO's main branch has dropped `v1beta1`"; with ESO at 2.x this should name the release that removed it (not looked up, and the line was corrected today). Line 494's check `git log --all -- '*.yaml' | xargs grep -l 'kind: Secret'` cannot work as written (it feeds log text to xargs as file names); not one of the fix kinds allowed.
- **Worth adding:** (1) a Google Secret Manager SecretStore example: the decision matrix lists GCP, the examples cover AWS, Azure and Vault only; (2) SOPS as a third option in the design matrix, since the Flux references in this handbook already use it; (3) moving a workload from Sealed Secrets to ESO without a gap.
- **Verdict:** keep as is. APIs are current and the rotation runbook now has a confirmation gate.

### compliance
- **Latest checked:** Checkov 3.4.14 (https://github.com/bridgecrewio/checkov/releases/tag/3.4.14), Kubescape v4.0.21 (https://github.com/kubescape/kubescape/releases/tag/v4.0.21). The SOC 2 criteria text itself: not checked (no lookup of the AICPA document in the time box).
- **Aligned in this pass:** nothing needed.
- **Out of date, not changed:** none found. The seven Kubescape SOC2 control IDs on line 36 were not re-verified against Kubescape v4 (needs the CLI's control list; the kubescape skills own that fact).
- **Worth adding:** (1) evidence and control mapping for Azure and GCP: evidence mode gives AWS CLI commands only; (2) change-management evidence (CC8.1) from the Git host: branch protection, required reviews, merged pull request history; (3) a cross-map to ISO 27001 or PCI DSS for teams that face more than one audit.
- **Verdict:** keep as is. It is a thin router over `references/compliance.md` and does that job.

## Security: scanning and runtime

### kubescape
- **Latest checked:** Kubescape CLI v4.0.21, published 2026-11-13 (https://github.com/kubescape/kubescape/releases/latest).
- **Aligned in this pass:** nothing needed; the skill already targets v4 and names v4.0.21 behaviour.
- **Out of date, not changed:** none found. Not re-verified: the CIS framework names in the wizard (`cis-eks-t1.8.0` and the others) and the claim that `kubescape/github-action` bundles CLI v3.0.21; both need a live run.
- **Worth adding:** (1) an auditor-readable report export for the CIS and SOC2 use case, since every mode ends in a terminal card only; (2) air-gapped use with pre-downloaded framework artifacts, which the reference mentions twice and no mode covers; (3) a single-workload or single-control scan to recheck one finding after a fix.
- **Verdict:** keep as is. Current with the latest CLI, clear boundary with the operator, gates on every write.

### kubescape-operator
- **Latest checked:** kubescape-operator chart 1.42.0, published 2026-11-06 (https://github.com/kubescape/helm-charts/releases/latest); scanner and CLI v4.0.21 (https://github.com/kubescape/kubescape/releases/latest).
- **Aligned in this pass:** nothing needed; chart 1.42.0 and scanner v4.0.21 are the latest of both.
- **Out of date, not changed:** none found.
- **Worth adding:** (1) a handoff to `incident-response` when a runtime alert fires in production, the skill stops at "show the alert"; (2) an uninstall path (APIService, CRDs, stored profiles), the reference only covers the accidental Flux uninstall; (3) sizing guidance for large clusters as a named step, today it sits in two debug rows.
- **Verdict:** keep as is. The most carefully versioned skill of the five.

### trivy
- **Latest checked:** Trivy v0.77.0, published 2026-12-01 (https://github.com/aquasecurity/trivy/releases/latest); Trivy Operator v0.37.0, Helm chart 0.39.0 (https://github.com/aquasecurity/trivy-operator/blob/main/deploy/helm/Chart.yaml).
- **Aligned in this pass:** `trivy k8s --report summary cluster` became `trivy k8s --report summary` in SKILL.md. The command is now `trivy kubernetes [flags] [CONTEXT]`, so `cluster` is read as a kube context name (https://github.com/aquasecurity/trivy/blob/main/docs/guide/references/configuration/cli/trivy_kubernetes.md).
- **Out of date, not changed:** `references/trivy.md` lines 297, 300, 303 still pass `cluster`, and line 303 uses `--namespace production` where the current page lists `--include-namespaces` (not my file). Pins Renovate owns: setup-trivy `version: v0.76.0` (latest v0.77.0), Trivy Operator chart `0.33.2` (latest 0.39.0). The minimum-version guard `0.50.0` was not checked against the release that added `trivy registry login`, which the skill recommends.
- **Worth adding:** (1) VEX to mark a CVE not affected, the reference has no mention and offers `.trivyignore` only; (2) vulnerability database download failures and caching in CI, plus air-gapped use (one mention); (3) scoping the one-shot `k8s` scan to image CVEs, since its default scanners are `vuln,misconfig,secret,rbac` and the mode says it is not posture scanning.
- **Verdict:** improve. The skill is sound, but its reference carries a `k8s` syntax that no longer works and two pins a release or more behind.

### checkov
- **Latest checked:** Checkov 3.4.14, published 2026-12-01 (https://github.com/bridgecrewio/checkov/releases/latest).
- **Aligned in this pass:** nothing needed; `--download-external-modules`, `--deep-analysis`, `--enable-secret-scan-all-files` and `--scan-secrets-history` are all still defined (https://github.com/bridgecrewio/checkov/blob/main/checkov/common/util/ext_argument_parser.py).
- **Out of date, not changed:** pre-commit hook `rev: 3.2.451` in `references/checkov.md` line 110, two minor lines behind 3.4.14 (a pin Renovate owns). `--deep-analysis` is missing from Checkov's own CLI reference page although the parser still has it; worth a live check before the next release.
- **Worth adding:** (1) a `ci` mode with a GitHub Actions gate and SARIF upload, as kubescape and trivy have; the reference mentions `checkov-action` three times but the mode table has no entry; (2) a rule for inline `checkov:skip` comments (reason and review date), matching the expiry rule trivy applies to `.trivyignore`; (3) a wizard question for non-Terraform IaC (CloudFormation, Bicep, Kubernetes), which `multi` only partly covers.
- **Verdict:** keep as is. Flags are current and the skill no longer installs anything; only the hook pin is behind.

### runtime-security
- **Latest checked:** Falco 0.45.2, published 2026-10-29 (https://github.com/falcosecurity/falco/releases/latest); falco chart 9.2.2 (https://github.com/falcosecurity/charts/releases/tag/falco-9.2.2); Falcosidekick 2.35.1 (https://github.com/falcosecurity/falcosidekick/releases/latest).
- **Aligned in this pass:** nothing changed for versions; the chart stays at `--version 8.0.5` (Falco 0.43.1) as settled today.
- **Out of date, not changed:** the 8.0.5 pin is two Falco minors behind; raising it needs `examples/runtime-security/falco-values.yaml` to drop `falco.grpc` and `falco.grpc_output` and a live test. Chart 9.0.0 also dropped the legacy eBPF probe (https://github.com/falcosecurity/charts/blob/master/charts/falco/BREAKING-CHANGES.md), so SKILL.md line 89 and `references/runtime-security.md` line 31, which still offer the classic probe, turn false at that bump. `references/runtime-security.md` line 292 tells users to enable gRPC for Falcosidekick, against the values file's own comment that it uses HTTP output. "GKE Autopilot ... no DaemonSet scheduling" (line 91) was not verified.
- **Worth adding:** (1) tuning a noisy default rule with an exception or override instead of editing it, the reference has no mention of either; (2) rule and plugin updates with falcoctl (no mention); (3) a handoff to `incident-response` when an alert fires, and Falco's own metrics for a dead-agent alert (no mention).
- **Verdict:** improve. It works at the pinned version, but the pin is held back by a values file using removed keys, and the reference is only loaded in `debug` mode.

## CI/CD and pull requests

### github-actions
- **Latest checked:** actions/checkout v7.0.1 (https://github.com/actions/checkout/releases/tag/v7.0.1); aws-actions/configure-aws-credentials v6.3.2 (https://github.com/aws-actions/configure-aws-credentials/releases/tag/v6.3.2); azure/login v3.1.0 (https://github.com/Azure/login/releases/tag/v3.1.0); actionlint v1.7.12 (https://github.com/rhysd/actionlint/releases/tag/v1.7.12).
- **Aligned in this pass:** nothing version-related needed. Handoffs in design mode now name `fluxcd`, `argocd` and `gcp`.
- **Out of date, not changed:** pins `actions/checkout` v7.0.0 (latest v7.0.1), `configure-aws-credentials` v6.2.1 (latest v6.3.2), `azure/login` v3.0.0 (latest v3.1.0): Renovate owns them. The default OIDC `sub` claim formats in debug mode were not re-checked against the GitHub docs (no lookup done).
- **Worth adding:** (1) a Google Cloud keyless login block beside AWS and Azure (today only a handoff to `gcp`); (2) a debug path for "workflow does not trigger" and "required check stuck pending" (path filters, skipped jobs); (3) concurrency and caching recipes (cancel-in-progress, dependency cache keys).
- **Verdict:** keep as is / improve: solid core, three common tasks missing.

### composite-actions
- **Latest checked:** nektos/act v0.2.99 (https://github.com/nektos/act/releases/tag/v0.2.99); actions/runner v2.339.0 (https://github.com/actions/runner/releases/tag/v2.339.0). Composite `action.yml` syntax was not re-checked against the GitHub docs page.
- **Aligned in this pass:** nothing version-related needed. The push, `gh pr create` and tag pushes are now asked first.
- **Out of date, not changed:** `argument-hint` and the Activation block list four modes (generate, review, secure, test) but the body also has `migrate` and `publish`; the brief freezes `argument-hint`. The `catthehacker/ubuntu:act-22.04` image tag was not verified. The PR flow still clones to `/tmp/action-scaffold`, outside the repository.
- **Worth adding:** (1) releasing and versioning an action that lives in a subdirectory of a monorepo (Marketplace needs root placement); (2) a decision guide: composite action or reusable workflow or JavaScript action; (3) list `migrate` and `publish` in `argument-hint` and Activation.
- **Verdict:** improve: content is good, the mode list in the frontmatter is behind the body.

### zizmor
- **Latest checked:** zizmor v1.33.1 (https://github.com/zizmorcore/zizmor/releases/tag/v1.33.1, notes at https://docs.zizmor.sh/release-notes/); zizmor-action v0.9.2 (https://github.com/zizmorcore/zizmor-action/releases/tag/v0.9.2).
- **Aligned in this pass:** nothing needed. The 1.30.0 to 1.33.1 notes record no removed or renamed flag; the `--collect` values the skill uses match `docs/usage.md`.
- **Out of date, not changed:** pin `rev: v1.29.0` and "verified against zizmor v1.29.0" (latest v1.33.1): Renovate and validators own the pin. Correction (12:30): the catalogue already had `self-repository` (1.30.0) with a version caveat; only `dangerous-checkout` (1.33.0) and root-aware collection (1.32.0) were missing. Both were added in the feature wave, and the count is now 42.
- **Worth adding:** (1) the two new audits and the root-aware collection note; (2) experimental workflow lockfile support (1.32.0), which `impostor-commit` and `ref-confusion` now read; (3) `ci` mode offers a to c but `references/zizmor.md` has an Option D (one run: SARIF, PR comment, gate): add it to the menu.
- **Verdict:** improve: accurate for 1.29, four releases behind on audits.

### triage
- **Latest checked:** GitHub CLI v2.107.0 (https://github.com/cli/cli/releases/tag/v2.107.0). The REST and GraphQL calls inside `triage_helper.py` were not re-verified: that needs a live pull request.
- **Aligned in this pass:** nothing version-related needed. Added the ask-once gate before commit, push, reply and resolve; the hooks sentence now also covers the push.
- **Out of date, not changed:** none found in the text. The helper disables git hooks on `add`, `commit`, `push`, `fetch` and `worktree add` with no option to keep them; honouring hooks by default needs a script change.
- **Worth adding:** (1) a helper option (or a documented validation step) that runs the repository's own pre-commit checks; (2) a stop-after-commit mode between `--dry-run` and the full run, so a fix can be inspected locally before any push; (3) `--all` covers unresolved review threads only: add review-summary bodies and conversation comments.
- **Verdict:** keep as is: careful and well gated; the hooks default is the one open design question.

### preflight
- **Latest checked:** kubescape v4.0.21 (https://github.com/kubescape/kubescape/releases/tag/v4.0.21); actionlint v1.7.12; zizmor v1.33.1; shellcheck v0.12.0 (https://github.com/koalaman/shellcheck/releases/tag/v0.12.0). The `kubescape scan framework nsa` command shape was not re-run against v4.
- **Aligned in this pass:** nothing needed in the part read (lines 1 to 230, plus the handoff table).
- **Out of date, not changed:** Terraform detection matches `aws_` and `azurerm_` only, not `google_`; no Argo CD Application detection, so nothing hands off to `argocd` or `gcp`: adding detection rows is a new check, too large for this pass. `kubectl apply --dry-run=server` runs automatically against whatever context is current, and kubescape writes its report to `/tmp/preflight-kubescape.json`.
- **Worth adding:** (1) Argo CD Application, AppProject and ApplicationSet checks with a handoff to `argocd`; (2) Google Cloud Terraform detection with a handoff to `gcp`; (3) name the kube context and ask before the server-side dry run, client-side otherwise.
- **Verdict:** improve: the broadest entry point, but it does not know the two stacks added in 2.0.0.

### kingfisher
- **Latest checked:** Kingfisher v2.22.0 (https://github.com/mongodb/kingfisher/releases/tag/v2.22.0, changelog at https://github.com/mongodb/kingfisher/blob/main/CHANGELOG.md).
- **Aligned in this pass:** nothing needed. No flag the skill uses (`--redact`, `--manage-baseline`, `--git-history`, `--no-validate`, `--validation-filter`, `--staged`, `config init`) is removed or renamed in v2.14.0 to v2.22.0.
- **Out of date, not changed:** pin `rev: v2.13.0` (latest v2.22.0): Renovate owns it and `tests/kingfisher-hook.sh` asserts on it. "Verified against Kingfisher v2.0.0" (Never do these) is older than the pin. v2.18.0 changed confidence handling (an explicitly selected lower-confidence rule now errors without `--confidence low`) and v2.22.0 migrated rule ids (old E2B and Firecrawl ids no longer work with `validate --rule`): both need a live re-test.
- **Worth adding:** (1) `kingfisher view` for visual report triage (v2.19.0); (2) the file-scoped pre-commit hooks that honour `--all-files` and `--files` (v2.20.0); (3) a note that changed rule ids open new code-scanning alerts for findings already reported (v2.22.0).
- **Verdict:** improve: safe as written, nine minor releases behind on features.

## Cloud, MCP and cost

### aws
- **Latest checked:** terraform-provider-aws v6.75.0 (https://github.com/hashicorp/terraform-provider-aws/releases/latest). CloudFront, WAF and Firewall Manager carry no version of their own. The seven `aws_cloudfront_*` resources in the skill's table, plus `aws_wafv2_web_acl` and `aws_fms_policy`, still have a doc page on the provider's main branch.
- **Aligned in this pass:** nothing needed for the release line. Added the missing `orgs` line to the Activation list (the wizard and argument-hint already had it).
- **Out of date, not changed:** the scaffold's floor is `aws >= 5.0.0` (line 376) while the provider is on 6.x: a version constraint, left alone. Lines 129 and 376 separate attributes with `;`, which is not valid HCL: not one of the allowed fix kinds. `guardduty:DisassociateFromMasterAccount` (line 249) was not checked against the current IAM action list.
- **Worth adding:** (1) a debug mode for what people actually paste: 403 from an S3 origin behind OAC, 502/504 from the origin, a cache that never hits; (2) how to read WAF logs after a rule sits in Count, so "Count first, then Block" has a second half; (3) the IAM and IRSA patterns the old description promised: the body has none.
- **Verdict:** improve. The checklists are sound, but the name says "aws" and the body is edge plus Organizations; either widen it or rename it at the next major.

### aws-profile
- **Latest checked:** AWS CLI 2.43.7 (https://github.com/aws/aws-cli/tags); Granted v0.40.0 (https://github.com/fwdcloudsec/granted/releases/latest); Claude Code MCP docs (https://code.claude.com/docs/en/mcp).
- **Aligned in this pass:** Claude Code servers are read from and patched in `.mcp.json` in the project root (four places said `~/.claude/settings.json`); `~/.claude.json` is neither opened nor edited, and user-scoped servers go through the user's own `claude mcp list`, `claude mcp remove` and `claude mcp add --scope user`.
- **Out of date, not changed:** `~/.vscode/mcp.json` as VS Code's global file (lines 128, 135, 175, 184) is not a location the VS Code docs list: they name `.mcp.json` at the workspace root, the editor-managed `.vscode/mcp.json` and profile `mcp.json`, and `~/.copilot/mcp-config.json` (https://code.visualstudio.com/docs/agents/reference/mcp-configuration). Same text is in references/aws-mcp-profiles.md and examples/mcp/aws-multiprofile, so it is too large for this pass. `MCP: Restart Server` (line 192) is not on that page, which lists `MCP: List Servers`: needs a live check.
- **Worth adding:** (1) a health check mode that runs the reference's section 13 checklist for one server; (2) local-scoped Claude Code servers, which `status` cannot see; (3) Windows paths for the config files.
- **Verdict:** improve. Nothing else in the handbook does this, but half its file paths (VS Code) need the correction above before it can be trusted.

### azure
- **Latest checked:** terraform-provider-azurerm v5.16.0 (https://github.com/hashicorp/terraform-provider-azurerm/releases/latest); Azure/login v3.1.0 (https://github.com/Azure/login/releases/latest); azure-workload-identity v1.6.3.
- **Aligned in this pass:** nothing needed in the release line. `workload_identity_enabled`, `oidc_issuer_enabled`, `only_critical_addons_enabled`, `network_plugin_mode` and `zones` are in the provider's current AKS doc, and `azurerm_federated_identity_credential` takes `user_assigned_identity_id` as the skill's 5.0 note says.
- **Out of date, not changed:** `azurerm_resource_group_tag` (lines 196, 455) has no doc page and no hit in a code search of the provider, and `node_resource_group_tags` (lines 455, 457) is not in the AKS resource doc (https://github.com/hashicorp/terraform-provider-azurerm/blob/main/website/docs/r/kubernetes_cluster.html.markdown). The MC_ tagging example would fail `terraform validate`; the fix needs a tested replacement in the skill and in references/azure.md (lines 154, 173). `azure/login` is pinned at v2.2.0 (line 90), latest v3.1.0: Renovate's.
- **Worth adding:** (1) a debug mode for a federated login that fails (subject or audience mismatch), since that is the usual first contact; (2) AKS version and node image upgrades, which the aks mode stops short of; (3) gates on the `az ... create` blocks in identity, tagging and rbac, as the bootstrap block now has.
- **Verdict:** improve. Identity and RBAC are good; the MC_ tagging example is the one part that is wrong today.

### mcp
- **Latest checked:** MCP specification revision 2026-07-28 (https://modelcontextprotocol.io/specification/latest/basic/transports); typescript-sdk v2.5.0; python-sdk v2.3.0; inspector 2.19.0, which is the version the skill pins.
- **Aligned in this pass:** create step 1 offered `HTTP+SSE`; the specification's standard transports are stdio and Streamable HTTP, and references/mcp.md already prefers Streamable HTTP, so the step now says `Streamable HTTP`.
- **Out of date, not changed:** references/mcp.md still teaches `SSEServerTransport` and an HTTP/SSE section while both SDKs are on 2.x: not my file, and it needs a run against the SDK. Review item "capability negotiation" (line 43): the 2026-07-28 transports page describes the `initialize` handshake as belonging to earlier revisions, so the checklist needs a version-aware rewrite. The VS Code block (lines 252 to 255) puts `mcpServers` in `.vscode/mcp.json`; VS Code's docs and references/setup-agents-schemas.md line 221 use `servers` there, but all of examples/mcp/aws-multiprofile uses `mcpServers`, so it is a cross-file change.
- **Worth adding:** (1) how to authenticate a remote server: the skill says "add authentication" and names no method; (2) a client path: the intro says "server or client" and no mode builds or reviews a client; (3) moving a server from SDK 1.x to 2.x.
- **Verdict:** improve. The create, review and debug modes are short and usable; configure-aws is two thirds of the file and overlaps aws-profile, so it could move there.

### finops
- **Latest checked:** Infracost v0.10.54 (https://github.com/infracost/infracost/releases/latest); OpenCost v1.121.5 (https://github.com/opencost/opencost/releases/latest).
- **Aligned in this pass:** nothing needed. The skill body names no version or flag beyond `infracost diff`.
- **Out of date, not changed:** examples/finops/opencost/opencost.yaml pins chart 2.5.33 (OpenCost 1.121.3), two patches behind: Renovate's. The "Verified against" line in references/finops.md says `infracost/actions/diff` v4.2.0 and chart 2.5.32, while the examples pin v5.0.1 and 2.5.33: not my file.
- **Worth adding:** (1) the tag layers for Azure and Google Cloud: layer three is AWS Config only; (2) a budget or anomaly alert once OpenCost allocates cost; (3) a follow-up from `audit` on idle and unallocated cost: what to do with the number.
- **Verdict:** keep as is. Small, points at a tested example, and its description was the only one of the five that already had triggers.

## Observability and operations

### observability
- **Latest checked:** Prometheus v3.17.0 (https://github.com/prometheus/prometheus/releases), k6 v2.4.0 (https://github.com/grafana/k6/releases), Grafana v13.4.0, OpenTelemetry Collector v0.167.0. k6 v2.0.0 removed `--no-summary`, `k6 login`, the `externally-controlled` executor and `options.ext.loadimpact` (https://github.com/grafana/k6/releases/tag/v2.0.0); the skill's `k6 run --out json=...` is not affected.
- **Aligned in this pass:** nothing needed for the releases. Fixed the burn-rate comments, which contradicted their own multipliers (14.4x for 1h is 2% of a 30-day budget, 6x for 6h is 5%), and gated the k6 run on a confirmed target.
- **Out of date, not changed:** the k6 version note stops at 1.x ("must be >= 1.0.0", "v0.x and v1.x have incompatible JavaScript API syntax") while k6 is at 2.4.0; rewording it needs a script run on v2. PromQL in the SLO block was not run against Prometheus 3.
- **Worth adding:** (1) real multiwindow burn-rate rules: the skill says "multiwindow" but each alert uses one window; (2) an alert debugging path for "the alert never fired" (label mismatch, `for:`, absent series) with rule unit tests, which the `alert-label-mismatch` eval already expects; (3) an OpenTelemetry Collector pipeline mode, since the skill only instruments the application.
- **Verdict:** improve. It is the default entry for metrics and alerts and the content is sound, but SLO alerts and alert debugging are thinner than what users ask for.

### datadog
- **Latest checked:** Datadog Agent 7.86.1 (https://github.com/DataDog/datadog-agent/releases), Helm chart datadog-3.283.1 (https://github.com/DataDog/helm-charts/releases), pup v3.2.2 (https://github.com/DataDog/pup/releases). Flags and chart values were not compared one by one (time box).
- **Aligned in this pass:** nothing release-related. The description no longer promises Synthetic tests or Log Management, which have no mode in the body; the `investigate` resolution phase now waits for a yes before it resolves a monitor or posts.
- **Out of date, not changed:** `agent check apm` in `debug` and the Datadog MCP capabilities (resolve monitor, post update, create notebook) were not verified against https://docs.datadoghq.com/mcp_server/ and need a live test. The setup command installs the chart with no `--version` pin. `argument-hint` omits the `pup` and `llmo` modes the body has (frontmatter key frozen in this pass).
- **Worth adding:** (1) a `synthetic` mode (the reference has a Synthetic Monitoring section, the skill has none); (2) a log pipeline and log-based metric mode; (3) a pinned chart version with a Renovate annotation in `setup`.
- **Verdict:** improve. Broad and useful, but the body, the argument hint and the reference list different sets of modes.

### dynatrace
- **Latest checked:** Dynatrace Operator v1.11.1, 2026-10-22 (https://github.com/Dynatrace/dynatrace-operator/releases); remote Dynatrace MCP server documentation, changelog 2026-11-26 (https://docs.dynatrace.com/docs/dynatrace-intelligence/dynatrace-mcp).
- **Aligned in this pass:** removed the retired local server's `execute_dql` and `DT_GRAIL_QUERY_BUDGET_GB`. The documentation's tool table has no tool that chats with Davis CoPilot, sends Slack or email, creates a notebook or closes a Problem, so phases 3 and 4 of `investigate` now use problem details and the analyzer tools and hand the writes to a person. `metadataEnrichment: true` became `metadataEnrichment.enabled: true`, as in the reference's DynaKube.
- **Out of date, not changed:** chart pin `--version 1.11.0` (latest 1.11.1; Renovate owns it). `references/dynatrace.md` lines 46-47 still summarise the workflow as "Davis Copilot analysis" and "close Problem with note, send Slack update, create Notebook" (not my file). `setup` step 1 offers "fullStack"; whether the v1beta6 field is still `classicFullStack` was not checked. The apiToken scope list was not re-verified.
- **Worth adding:** (1) a DQL mode: the remote server generates, explains and runs queries, and cost control matters there; (2) security findings (vulnerabilities, compliance), which the remote server lists and the skill ignores; (3) OpenTelemetry (OTLP) ingest as the alternative to the OneAgent SDK for custom spans.
- **Verdict:** improve. Deployment and Terraform parts hold; the MCP-driven part was written for a server that no longer exists and is only patched here.

### dora
- **Latest checked:** DORA software delivery metrics guide, updated 2026-01-05, five metrics (https://dora.dev/guides/dora-metrics/); history of the renames (https://dora.dev/insights/dora-metrics-history/). Pushgateway v1.11.4 (no pin in the skill).
- **Aligned in this pass:** one note under the intro maps the handbook's four names to DORA's current five, with the 2023 and 2024 changes. No definition, formula, threshold or band was touched.
- **Out of date, not changed:** the whole skill is the four-metric model with the 2023 bands; moving to five metrics changes recording rules, the dashboard JSON, the reference and an eval, so it is too large for this pass. The MTTR rule counts every incident, where failed deployment recovery time counts only those a deployment caused. Whether Grafana 13 still serves the legacy `POST /api/dashboards/db` was not checked.
- **Worth adding:** (1) deployment rework rate: metric, recording rule, panel; (2) a recovery-time rule filtered to incidents with `dora_incident_caused_by_deploy`; (3) a mode that computes the metrics from a deploy log and an incident list, since the counting rules live only in `references/dora.md` and the eval asks exactly that.
- **Verdict:** improve. Correct for what it defines, one model behind the source it is named after.

### chaos
- **Latest checked:** Litmus 3.33.0, 2026-10-15 (https://github.com/litmuschaos/litmus/releases); Chaos Mesh v2.8.9, 2026-11-28 (https://github.com/chaos-mesh/chaos-mesh/releases); CNCF project page for Litmus (https://www.cncf.io/projects/litmus/).
- **Aligned in this pass:** "CNCF graduated" became "CNCF incubating" for Litmus (incubating since 2022-01-11 per the CNCF page). Added a yes-gate before the Helm installs and before fault injection in a GameDay, and a handoff to incident-response when a fault causes real impact.
- **Out of date, not changed:** chart pins `litmuschaos/litmus 3.9.0` and `chaos-mesh 2.7.0` (latest 3.33.0 and 2.8.9; Renovate and validators own them). `references/chaos.md` lines 8 and 16 still say "CNCF graduated" (not my file). The `litmuschaos.io/v1alpha1` and `chaos-mesh.org/v1alpha1` kinds were not re-validated against the current CRDs (needs a cluster).
- **Worth adding:** (1) an abort procedure: how to stop a running experiment and confirm the fault is gone; (2) a production guardrail checklist (namespace allow-list, PodDisruptionBudget check, halt condition tied to an alert); (3) faults above the pod: zone loss and dependency latency.
- **Verdict:** keep as is, after the pins are refreshed. Scope is clear and it does not overlap a neighbour.

### incident-response
- **Latest checked:** tool-neutral, so no release. Its DORA wording was compared with https://dora.dev/guides/dora-metrics/ (updated 2026-01-05) and matches. The Google SRE citation in `start` was not re-fetched (time box).
- **Aligned in this pass:** description cut from 498 to 280 characters in the brief's format, Preview prefix kept. Added Argo CD to the technical handoffs (intro and the `mitigate` table), next to Flux.
- **Out of date, not changed:** none found.
- **Worth adding:** (1) a handover step for long incidents: shift change, resuming from the timeline file in a new session; (2) a short security-incident branch, since `start` only says the team's own process begins; (3) cloud-level mitigation handoffs to `aws`, `azure` and `gcp`.
- **Verdict:** keep as is (Preview). The `incident` and `postmortem` modes of `product` cover the same two outputs; point them here for a live incident, or merge them into this skill when it leaves Preview.

## Developer experience and agent setup

### start
- **Latest checked:** not checked against a vendor release: the skill uses only `git ls-files` and file reads. Checked instead that all 55 distinct `/platform-skills:<name>` commands it proposes resolve to `skills/<name>/SKILL.md` (all present, including `argocd`, `gcp`, `incident-response`).
- **Aligned in this pass:** description only (452 -> 259 characters); table untouched as instructed.
- **Out of date, not changed:** the body still says "this handbook" where the description now says "plugin" (cosmetic). Modes named in the table (for example `fluxcd audit`, `gcp gke`) were not each verified against the target skill's mode list: needs a scripted check.
- **Worth adding:** (1) monorepo handling: propose per sub-project when several directories each hold a full stack, instead of one global top five; (2) a test that asserts every command and mode in the table exists, so a renamed mode cannot leave a dead proposal; (3) evidence rows for GitLab CI or other CI files, answered with "not covered" instead of silence.
- **Verdict:** keep as is. It is read-only, ends with an offer, and is the right entry point for auto-discovery.

### awesome-docs
- **Latest checked:** svgexport 0.4.2 (https://github.com/piqnt/svgexport, `package.json` on master; no GitHub releases; depends on `puppeteer ^3.0.2`). GitHub SVG sanitising rules not re-checked: needs a live render test.
- **Aligned in this pass:** nothing needed in the body. The old description said "four SVG patterns"; the body has six, and the new description gives no count.
- **Out of date, not changed:** PNG export leans on svgexport, whose Puppeteer pin is several major versions old: left because the skill only documents a manual step and replacing the tool needs a test. `generate`, `convert` and `update` end with `git add ... && git commit` and no question: not one of the allowed fix kinds, see "Not done" in the report.
- **Worth adding:** (1) ask before committing, or stop at "files written, here is the commit command"; (2) a `prefers-reduced-motion` and light/dark check in `audit` (accessibility of animated SVG); (3) a static Mermaid fallback for readers and platforms that strip SVG animation.
- **Verdict:** improve. Useful and distinct from `document`, but the automatic commits should become offers now that the skill loads from a plain request.

### document
- **Latest checked:** OpenAPI Specification 3.2.1 (https://github.com/OAI/OpenAPI-Specification/releases/latest); Redocly CLI 2.91.0 (`lint` and `build-docs` both still listed in the v2 command index); Material for MkDocs 9.8.2; TypeDoc v0.28.20; Docusaurus v3.10.2; interrogate 1.7.0.
- **Aligned in this pass:** nothing needed: every command the skill runs still exists.
- **Out of date, not changed:** (1) `site` mode recommends "MkDocs + mkdocstrings + Material theme"; the Material for MkDocs README now states end of life on 2027-05-05 and names Zensical as successor: a recommendation change, too large for this pass. (2) `openapi` mode targets 3.1 while 3.2 is current: 3.1 is still valid, so left. (3) `typedoc-material-theme` not verified as maintained.
- **Worth adding:** (1) Zensical as the Python docs-site option, with the migration note from `mkdocs.yml`; (2) OpenAPI 3.2 output as an option, and a breaking-change check between two spec versions in CI; (3) a docs link check and a "docs build in CI" step for the `site` mode.
- **Verdict:** improve. Sound and short (86 lines), but the site recommendation will be wrong within five months.

### product
- **Latest checked:** not checked: the skill covers writing frameworks (SPACE, RFC, ADR, postmortem), not a versioned tool.
- **Aligned in this pass:** added the pointer to `incident-response` (Preview) under the `incident` mode; description now sends live incidents there.
- **Out of date, not changed:** `incident` and `postmortem` now overlap with `incident-response update` and `incident-response postmortem`: two skills produce a postmortem with different section lists. Left because merging modes is a structural change.
- **Worth adding:** (1) decide one owner for the postmortem template and have the other skill hand off; (2) a deprecation or migration announcement template (the most common platform-team communication not covered); (3) an SLO and error-budget policy document mode.
- **Verdict:** keep as is for 2.0.0; when `incident-response` leaves Preview, merge the `incident` and `postmortem` modes into it.

### self-improve
- **Latest checked:** Claude Code v2.1.346 (https://github.com/anthropics/claude-code/releases/latest). The hooks reference still lists `SessionStart`, `SessionEnd`, `PostToolUseFailure`, `PreCompact` and `"async": true` on command hooks, as the skill uses them.
- **Aligned in this pass:** nothing needed for hook names. Three wording fixes for act-without-asking (lines 21, 340, 431), see the report.
- **Out of date, not changed:** (1) `references/agent-self-improve.md:65` still says "default to `~/.claude/` and auto-create", which now disagrees with SKILL.md line 21 (not my file). (2) Lines 463 ("Write to it before responding whenever") and 494 ("Before unsolicited proactive action") keep the proactive wording, now scoped by the new lead sentence at 431; left per the instruction to edit only headings and lead sentences. (3) The Claude Code subagent docs now list a `memory` frontmatter field and Claude Code keeps its own memory files; the skill does not say how `.learnings/` coexists with them.
- **Worth adding:** (1) a short "how this differs from Claude Code's built-in memory, and when to use which" section; (2) a `doctor` mode: are the hooks wired once, is `learnings.sh` on PATH, is the drain lock stale; (3) an uninstall mode that removes the hooks and scripts it installed.
- **Verdict:** improve. The learnings log (init, log, recall, promote, revoke) is solid; the "Proactive Agent Protocols" half (WAL, VFM, ADL, heartbeat) is a second product in the same 511-line file and is what the security review flagged: move it to the reference or its own opt-in skill.

### token-optimizer
- **Latest checked:** Claude Code v2.1.346; GitHub Copilot CLI v1.0.125 (https://github.com/github/copilot-cli/releases/latest); yq v4.54.3; jq 1.8.2.
- **Aligned in this pass:** nothing changed for versions. Two defect fixes (line-number pointer, user-scope copy gate), see the report.
- **Out of date, not changed:** (1) "Verified valid on Copilot CLI 1.0.59" and the model list (`claude-haiku-4.5`, `gpt-5-mini`, `gpt-5.4-mini`, coordinator `claude-sonnet-4.6`): latest CLI is 1.0.125, so the list needs a live re-check. (2) Ownership marker and "no savings figure is published" both pin `v1.41.0` while the release is 2.0.0: a pin that validators and `remove` match on, left. (3) Line 419 says the shipped worker "sets no limit of any kind"; the subagent docs now list `maxTurns` as a frontmatter field, an enforceable control the reader template (under `examples/`, not mine) could set.
- **Worth adding:** (1) `maxTurns` on the Claude Code reader, reported by `doctor` as enforced, separate from the three instruction-only budgets; (2) re-verify Copilot CLI model ids and whether `preToolUse` now carries a worker identity, which is the stated blocker for `redirect` there; (3) a published benchmark result, since the skill still ships no savings figure.
- **Verdict:** improve. Careful and honest about what is unverified, but at 697 lines it is the longest skill here: move `doctor`, `benchmark` and `remove` detail into `references/token-optimizer.md`.

### ai-governance
- **Latest checked:** Claude Code v2.1.346 hooks reference (`PreToolUse`, `PostToolUse`, `permissionDecision`); Copilot hooks configuration reference (`.github/hooks`, `"version": 1`, `preToolUse`, `postToolUse`, `bash`, `timeoutSec`, `permissionDecision`, `disableAllHooks` all present); yq v4.54.3 (https://github.com/mikefarah/yq/releases/latest).
- **Aligned in this pass:** nothing needed in the body. The old description promised "why did the AI agent hook not fire"; no mode answers that, so the new description drops it.
- **Out of date, not changed:** line 247 refers to "Phase 4" (durable audit ingestion), a roadmap term the skill never defines: cosmetic. Step 1 detects `.cursor/` and `.codex/` but hooks are generated only for Copilot and Claude Code: a scope statement is missing, adding one is new content.
- **Worth adding:** (1) a `doctor` mode for a hook that does not fire: `disableAllHooks`, missing executable bit, missing yq, double wiring with the `platform-guardrails` plugin; (2) say plainly which detected clients get no session hook and are covered only by the merge-time check; (3) rules for MCP tool calls, not only file paths and shell commands.
- **Verdict:** keep as is. Body matches both vendors' current hook formats, never prints an allow decision, and states its bootstrap order.

### setup-agents
- **Latest checked:** Windsurf rules docs (`.windsurfrules` is still imported by default, beside `.windsurf/rules/` and `.devin/rules/`); Claude Code v2.1.346; Codex rust-v0.177.3 (https://github.com/openai/codex/releases/latest). Cursor rules page not checked: the URL tried returned 404.
- **Aligned in this pass:** nothing needed in SKILL.md; closing line changed from "log" to "offer to log" (it contradicted `review`'s "no writes").
- **Out of date, not changed:** `references/setup-agents.md:64` detects Windsurf only by `.windsurfrules`; a repository that uses the `.windsurf/rules/` directory form is not detected (reference file, not mine; needs a look at the render script too).
- **Worth adding:** (1) detect and write the Windsurf directory form; (2) a note on Claude Code's own `/init`, which also writes CLAUDE.md, so the two do not overwrite each other; (3) a dry-run that prints the file list before `generate` writes anything.
- **Verdict:** keep as is. A 37-line router into mode-specific references is the right shape; the work is in the references.
