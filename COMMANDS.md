# Commands

In Claude Code every skill is a slash command: `/platform-skills:<name> [arguments]`. The first argument is usually a mode such as `review`, `debug` or `generate`. Leave the arguments off and the command asks what you want to do.

```text
/platform-skills:preflight k8s/payments/ --env prod
/platform-skills:gitops debug HelmRelease payments-api is stuck NotReady
/platform-skills:pr-review full 482
```

Copilot, Cursor and Codex load the same skills under another name: `/platform-skills-<name>` in Copilot and Cursor, `$platform-skills-<name>` in Codex. [INSTALLATION.md](INSTALLATION.md) covers each tool.

Each command links to its skill file, which lists every mode, the questions it asks and the checks it runs. The docs site has the same pages at <https://nitinjain999.github.io/platform-skills/commands/kubernetes> (swap in the command name).

Do not edit the tables by hand. `scripts/build-commands.sh` writes them from the `description` and `argument-hint` in each skill's frontmatter, and CI fails when they are out of date.

<!-- BEGIN GENERATED COMMANDS: edit skills/<name>/SKILL.md, then run bash scripts/build-commands.sh -->

59 commands in 6 domain groups, plus the router skill.

## Kubernetes

Also published on its own as the `platform-kubernetes` plugin, where each command runs as `/platform-kubernetes:<name>`.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:kubernetes`](skills/kubernetes/SKILL.md) | Scaffold namespace baselines, fix RBAC errors, harden workloads and debug failing pods on Kubernetes. | `[baseline\|rbac\|workload\|debug] [namespace or manifest path]` |
| [`/platform-skills:debug`](skills/debug/SKILL.md) | Troubleshoot any platform symptom: classify the layer, gather evidence, find the cause, propose a fix and rollback. | `[timeline <minutes>\|symptom or error message]` |
| [`/platform-skills:helmchart`](skills/helmchart/SKILL.md) | Scaffold, lint, review, security-audit and test Helm charts, and check that a helm upgrade is safe. | `[create\|lint\|review\|security\|upgrade\|schema\|test\|deps] [chart path]` |
| [`/platform-skills:karpenter`](skills/karpenter/SKILL.md) | Design, debug, review and upgrade Karpenter node autoscaling on EKS. | `[generate\|debug\|review\|audit\|plan\|migrate\|upgrade] [description or file path]` |
| [`/platform-skills:keda`](skills/keda/SKILL.md) | Design, debug and review KEDA event-driven autoscaling with ScaledObject and ScaledJob. | `[scale\|debug\|review\|generate] [description or file path]` |
| [`/platform-skills:gateway-api`](skills/gateway-api/SKILL.md) | Migrate from the retired ingress-nginx controller to Kubernetes Gateway API with Envoy Gateway, and debug routes. | `[assess\|convert\|scaffold\|cutover\|debug\|review\|rollback] [namespace, file, or description]` |
| [`/platform-skills:linkerd`](skills/linkerd/SKILL.md) | Diagnose Linkerd service mesh problems: proxy injection, mTLS, authorization policy, routing and multi-cluster. | `[describe the Linkerd symptom or paste linkerd check / viz output]` |
| [`/platform-skills:openshift`](skills/openshift/SKILL.md) | Debug OpenShift SCC rejections, set up Route TLS, run OpenShift GitOps and check cluster upgrades. | `[scc\|route\|gitops\|upgrade\|debug] [namespace or manifest path]` |
| [`/platform-skills:cluster-upgrade`](skills/cluster-upgrade/SKILL.md) | Plan, run and roll back a Kubernetes minor-version upgrade, EKS first. | `[plan\|scan\|addons\|drain\|rotate\|rollback\|validate] [cluster or target version]` |
| [`/platform-skills:backup-dr`](skills/backup-dr/SKILL.md) | Back up and restore Kubernetes workloads with Velero, and prove recovery works with restore drills. | `[install\|schedule\|drill\|restore\|dr\|debug] [namespace or cluster]` |
| [`/platform-skills:linux`](skills/linux/SKILL.md) | Diagnose Linux hosts and networks: DNS, load balancers, VPC routing, systemd, disk, cgroups and sysctl tuning. | `[topic: dns \| lb \| vpc \| process \| disk \| network \| security-groups \| troubleshoot]` |
| [`/platform-skills:cert-manager`](skills/cert-manager/SKILL.md) | Preview: issue, renew and debug TLS certificates on Kubernetes with cert-manager. | `[debug\|issuer\|certificate\|review\|renew] [certificate name and namespace, error text or manifest path]` |

## GitOps

Also published on its own as the `platform-gitops` plugin, where each command runs as `/platform-gitops:<name>`.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:fluxcd`](skills/fluxcd/SKILL.md) | Flux CD entry point: routes a Flux problem to a live debug trace, a repo audit or a Helm chart review. | `[describe your situation: a symptom, a repo path, or 'audit' / 'debug' / 'helm']` |
| [`/platform-skills:gitops`](skills/gitops/SKILL.md) | Debug live GitOps failures in Flux CD or Argo CD and audit a GitOps repository read-only. | `debug [describe symptom or paste flux/argocd output] \| audit [repo path or paste directory listing]` |
| [`/platform-skills:argocd`](skills/argocd/SKILL.md) | Preview: design, secure, debug and roll back Argo CD Applications, AppProjects and ApplicationSets. | `[design\|sync\|access\|debug\|rollback] [application, project, or symptom]` |
| [`/platform-skills:progressive-delivery`](skills/progressive-delivery/SKILL.md) | Canary releases with Flagger on Flux: shift traffic in steps, gate on metrics, promote or roll back automatically. | `[install\|canary\|metrics\|debug\|rollback] [app or namespace]` |
| [`/platform-skills:renovate`](skills/renovate/SKILL.md) | Generate renovate.json for the dependency files in a repo, plus a CI workflow and pre-commit hook that validate it. | `[generate\|workflow\|precommit\|all]` |
| [`/platform-skills:terraform`](skills/terraform/SKILL.md) | Review Terraform code or a plan for validation failures, blast radius, IAM risk and state impact. | `[paste terraform code, plan output, or describe the change]` |
| [`/platform-skills:commit`](skills/commit/SKILL.md) | Write Conventional Commits messages from a git diff or staged changes that explain why the change was made. | `[analyze\|generate\|stage\|validate] [optional: type/scope override or description]` |

## Security

Also published on its own as the `platform-security` plugin, where each command runs as `/platform-security:<name>`.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:pr-review`](skills/pr-review/SKILL.md) | Review an infrastructure pull request for cost, drift, ownership, SOC 2, deprecated APIs and rollback risk. | `[cost\|drift\|ownership\|compliance\|upgrade\|rollback\|full] [PR number or diff]` |
| [`/platform-skills:kyverno`](skills/kyverno/SKILL.md) | Write, test, audit, debug and migrate CEL-based Kyverno admission policies. | `[generate\|test\|audit\|debug\|migrate] [policy description or file path]` |
| [`/platform-skills:opa`](skills/opa/SKILL.md) | Write, test, lint, explain and debug OPA Rego policies that Conftest runs on Terraform and Kubernetes files. | `[generate\|test\|validate\|explain\|debug] [policy description or file path]` |
| [`/platform-skills:supply-chain`](skills/supply-chain/SKILL.md) | Secure container builds in CI: Cosign keyless signing, Syft SBOMs, CVE gates and SLSA provenance. | `[audit\|sign\|sbom\|scan\|enforce\|slsa] [description or file path]` |
| [`/platform-skills:kubescape`](skills/kubescape/SKILL.md) | Scan Kubernetes manifests, Helm charts or a cluster against NSA, MITRE or CIS with the Kubescape CLI. | `[scan\|cluster\|ci\|exceptions\|fix\|vap\|image] [path, chart, framework or control]` |
| [`/platform-skills:kubescape-operator`](skills/kubescape-operator/SKILL.md) | Install and run the Kubescape operator for continuous in-cluster posture, CVE relevancy and runtime detection. | `[install\|vulns\|runtime\|netpol\|exceptions\|metrics\|debug] [namespace or workload]` |
| [`/platform-skills:trivy`](skills/trivy/SKILL.md) | Scan container images, filesystems, git repositories and SBOMs for CVEs, secrets and license violations with Trivy. | `[image\|fs\|repo\|secrets\|sbom\|k8s] [target]` |
| [`/platform-skills:checkov`](skills/checkov/SKILL.md) | Scan Terraform source and plans for security misconfigurations with Checkov, then fix or baseline the findings. | `[static\|plan\|secrets\|audit\|multi\|baseline\|fix\|scaffold] [path]` |
| [`/platform-skills:runtime-security`](skills/runtime-security/SKILL.md) | Detect threats inside running containers at the syscall level with Falco: install, write rules, route alerts. | `[install\|rules\|alerts\|debug\|harden] [description or symptom]` |
| [`/platform-skills:secrets`](skills/secrets/SKILL.md) | Set up, debug, rotate and audit Kubernetes secrets with External Secrets or Sealed Secrets. | `[design\|eso\|sealed\|rotate\|audit] [namespace or manifest path]` |
| [`/platform-skills:compliance`](skills/compliance/SKILL.md) | Map Terraform to SOC 2 Trust Services Criteria: gaps, controls, audit evidence, remediation. | `[topic: gap \| control \| evidence \| remediate \| checklist]` |

## CI/CD

Also published on its own as the `platform-cicd` plugin, where each command runs as `/platform-cicd:<name>`.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:github-actions`](skills/github-actions/SKILL.md) | Design, review, harden and debug GitHub Actions workflows: OIDC, SHA pinning, token permissions. | `[design\|security\|review\|debug] [workflow file path or description]` |
| [`/platform-skills:composite-actions`](skills/composite-actions/SKILL.md) | Generate, review, harden, test and publish composite GitHub Actions. | `[generate\|review\|secure\|test] [action.yml path or description]` |
| [`/platform-skills:zizmor`](skills/zizmor/SKILL.md) | Audit GitHub Actions workflows for security findings with zizmor, then fix, triage or gate them in CI. | `[scan\|audit\|fix\|triage\|config\|ci\|precommit\|explain] [path\|finding]` |
| [`/platform-skills:triage`](skills/triage/SKILL.md) | Triage PR review comments: classify each, fix the valid ones, draft replies (the full plugin posts them). | `<PR number> <comment ID> [--dry-run] [--no-resolve] \| --all <PR number> [--dry-run] [--no-resolve] [--repo OWNER/REPO]` |
| [`/platform-skills:preflight`](skills/preflight/SKILL.md) | Production-readiness check of a folder, repository or file before merge or deploy. | `[path/to/folder or file] [--bot\|--json] [--env prod\|staging\|dev] [--focus security\|correctness\|ops\|deprecations\|all] [--changed-only[=<ref>]] [--no-interview]` |
| [`/platform-skills:gitlab-ci`](skills/gitlab-ci/SKILL.md) | Preview: write, review, secure and debug GitLab CI/CD pipelines in .gitlab-ci.yml. | `[review\|generate\|secure\|debug\|migrate] [path to .gitlab-ci.yml, error message or description]` |

## Cloud and Operations

Also published on its own as the `platform-cloud-ops` plugin, where each command runs as `/platform-cloud-ops:<name>`.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:aws`](skills/aws/SKILL.md) | Build and review AWS CloudFront, WAF, Lambda@Edge, Firewall Manager and Organizations SCPs. | `[cloudfront\|waf\|lambda-edge\|multi-account\|orgs\|review\|terraform] [description or code]` |
| [`/platform-skills:azure`](skills/azure/SKILL.md) | Set up and review Azure Workload Identity, GitHub Actions OIDC, required tags, AKS and RBAC scope. | `[identity\|tagging\|aks\|rbac\|review] [description or Terraform snippet]` |
| [`/platform-skills:gcp`](skills/gcp/SKILL.md) | Preview: decide and debug Google Cloud GKE, keyless identity and IAM. | `[gke\|identity\|iam\|debug] [description, error message or manifest]` |
| [`/platform-skills:finops`](skills/finops/SKILL.md) | Estimate Terraform cost with Infracost, allocate cluster cost with OpenCost and enforce required cost tags. | `[estimate\|allocate\|tags\|audit] [path, PR or namespace]` |
| [`/platform-skills:observability`](skills/observability/SKILL.md) | Add logs, Prometheus metrics and OpenTelemetry traces to a service, plus Grafana dashboards, alerts and SLOs. | `[instrument\|dashboard\|alert\|slo\|loadtest\|capacity] [service description]` |
| [`/platform-skills:dora`](skills/dora/SKILL.md) | Instrument, chart, benchmark and debug DORA delivery metrics with GitHub Actions, Prometheus and Grafana. | `[instrument\|dashboard\|benchmark\|debug] [description or file path]` |
| [`/platform-skills:chaos`](skills/chaos/SKILL.md) | Design, run and debug chaos experiments on Kubernetes with Litmus Chaos or Chaos Mesh. | `[install\|experiment\|schedule\|gameday\|debug\|report] [description or file path]` |
| [`/platform-skills:incident-response`](skills/incident-response/SKILL.md) | Preview: run a live production incident from first alert to blameless postmortem. | `[start\|mitigate\|update\|close\|postmortem] [what is happening, or the timeline file path]` |

## Developer Experience

Also published on its own as the `platform-devex` plugin, where each command runs as `/platform-devex:<name>`.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:start`](skills/start/SKILL.md) | Start here: reads the repository's tracked files and proposes the three to five commands to run first, with evidence. | `[path] [what you are trying to do]` |
| [`/platform-skills:awesome-docs`](skills/awesome-docs/SKILL.md) | Generate, convert and maintain Markdown documents with animated, GitHub-safe SVG diagrams. | `[generate\|convert\|update\|diff\|audit\|preview\|export] [doc type or file path]` |
| [`/platform-skills:document`](skills/document/SKILL.md) | Generate and validate code documentation: docstrings, JSDoc, OpenAPI specs, docs sites and developer guides. | `[docstrings\|openapi\|site\|guide] [language/framework] [path or description]` |
| [`/platform-skills:product`](skills/product/SKILL.md) | Product thinking for platform work: friction audits, RFCs, ADRs, incident updates, postmortems, capacity and cost. | `[topic: devex \| friction \| rfc \| adr \| incident \| postmortem \| capacity \| cost \| review]` |
| [`/platform-skills:dockerfile`](skills/dockerfile/SKILL.md) | Preview: write, review, harden, slim and debug Dockerfiles and image builds. | `[review\|write\|slim\|debug\|ci] [Dockerfile path, stack, or error message]` |
| [`/platform-skills:dev-setup`](skills/dev-setup/SKILL.md) | Preview: get a fresh clone to a working dev environment with pinned tools, a dev container and a kind cluster. | `[check\|tools\|devcontainer\|cluster\|doctor] [path, version manager or error message]` |

## Full plugin only

These ship in `platform-skills` and in none of the domain plugins.

| Command | What it does | Arguments |
|---|---|---|
| [`/platform-skills:ai-governance`](skills/ai-governance/SKILL.md) | Generate policy gates for AI coding agents: hooks that deny protected edits and risky commands, plus a merge check. | `[generate\|check\|audit\|explain] [path]` |
| [`/platform-skills:aws-profile`](skills/aws-profile/SKILL.md) | Find, check and switch the AWS CLI profile your MCP servers use (SSO, Granted, role chains). | `[discover\|status\|switch <profile>\|login <profile>\|org-scan] [flags]` |
| [`/platform-skills:datadog`](skills/datadog/SKILL.md) | Set up and troubleshoot Datadog: Agent on Kubernetes, APM, monitors, dashboards, SLOs and LLM Observability. | `[setup\|instrument\|monitor\|dashboard\|slo\|investigate\|debug] [service or description]` |
| [`/platform-skills:dynatrace`](skills/dynatrace/SKILL.md) | Deploy and query Dynatrace: Operator and OneAgent on Kubernetes, custom spans, alerting, SLOs and dashboards. | `[setup\|instrument\|monitor\|slo\|dashboard\|investigate\|debug] [service or description]` |
| [`/platform-skills:kingfisher`](skills/kingfisher/SKILL.md) | Find leaked secrets with Kingfisher, show which are still live and guide revoking them. | `[scan\|audit\|validate\|revoke\|baseline\|triage\|config\|ci\|precommit\|explain] [target\|finding]` |
| [`/platform-skills:mcp`](skills/mcp/SKILL.md) | Build, review and debug MCP (Model Context Protocol) servers and clients. | `[create\|review\|debug] [typescript\|python] [description]` |
| [`/platform-skills:platform-skills`](skills/platform-skills/SKILL.md) | Route a platform engineering question that spans tools to the right workflow, with blast radius, validation and rollback. | none |
| [`/platform-skills:self-improve`](skills/self-improve/SKILL.md) | Set up and run a .learnings/ workspace and its capture hook: log errors and lessons, recall them, promote them to rules. | `[init [global\|local]\|log [LRN\|ERR\|FEAT]\|recall <terms>\|promote <ID>\|revoke <ID> <reason>\|migrate [global\|local]\|status\|resume\|review\|state]` |
| [`/platform-skills:setup-agents`](skills/setup-agents/SKILL.md) | Scaffold AI agent files for a repository: AGENTS.md, CLAUDE.md, Copilot and Cursor configs, from a scan and interview. | `[generate\|upgrade\|add\|review]` |
| [`/platform-skills:token-optimizer`](skills/token-optimizer/SKILL.md) | Route broad repository discovery to a cheaper worker model through each client's native subagents and a read hook. | `[inspect\|setup\|doctor\|explain\|benchmark\|report\|disable\|remove]` |

- `ai-governance`: Its job is to register a hook in Claude Code or GitHub Copilot settings and install a script the directory never reviews. The directory refused v1.45.10 for weakening permission controls, so it stays in the full plugin.
- `aws-profile`: Its job is reading the user's AWS CLI profile configuration, which the directory treats as reading a credential from the user's machine. It stays in the full plugin.
- `datadog`: Datadog publishes its own connector and plugin in the Claude directory, which query Datadog with the user's own sign-in. This skill signs in to Datadog with the pup CLI or API keys and sends requests to it, which the directory approves only after a person reviews it. It stays in the full plugin.
- `dynatrace`: Dynatrace publishes its own listing in the Claude directory, which queries Dynatrace with the user's own sign-in. This skill calls the Dynatrace API with a token, which the directory approves only after a person reviews it. It stays in the full plugin.
- `kingfisher`: Its job is to check whether a leaked secret is still live by sending it to the service that issued it, map what it can reach, and revoke it there. The directory approves a plugin that sends data to an outside service only after a person reviews it. Trivy in platform-security scans for secrets offline. It stays in the full plugin.
- `mcp`: Its job is to build, register and test MCP servers that run on the user's machine, and the directory accepts a local server only from a Verified organization. It stays in the full plugin.
- `platform-skills`: The router skill routes across every domain and reads references no single directory plugin ships. It stays in the full plugin.
- `self-improve`: Its job is to register a hook in Claude Code or GitHub Copilot settings and install a script the directory never reviews. The directory refused v1.45.10 for weakening permission controls, so it stays in the full plugin.
- `setup-agents`: It renders agent files from templates and a render script under assets/, which a Markdown-only plugin does not carry. It stays in the full plugin.
- `token-optimizer`: Its job is to register a hook in Claude Code or GitHub Copilot settings and install a script the directory never reviews. The directory refused v1.45.10 for weakening permission controls, so it stays in the full plugin.

<!-- END GENERATED COMMANDS -->

## Example prompts

Paste these as they are, or change the names to match your repository. The slash commands use the Claude Code names, so swap the prefix in other tools. The plain-language prompts work everywhere, because the agent picks the skill from its description.

Review before you merge:

```text
/platform-skills:preflight . --changed-only --env prod
```

```text
Review this Terraform plan for replacement risk, IAM scope, state impact, provider constraints, cost, compliance, and rollback.
```

```text
/platform-skills:pr-review full 482
```

```text
Triage the review comments on this PR. Classify valid fixes, questions, duplicates, and non-actionable comments. Apply safe fixes only.
```

Debug something that is broken:

```text
This pod is CrashLoopBackOff. Walk me through evidence collection, likely root causes, safe fixes, validation, and rollback.
```

```text
/platform-skills:gitops debug my Flux Kustomization is stuck NotReady after a merge. Start with evidence, then root cause, fix, validation, and rollback.
```

```text
We have an incident. Build a troubleshooting plan with symptom, evidence, hypotheses, diagnosis commands, safe fixes, validation, prevention, and rollback.
```

Generate something new:

```text
Generate a production-ready Kubernetes Deployment, Service, HPA, PDB, and NetworkPolicy for this app. Include validation commands and rollback steps.
```

```text
Generate a GitHub Actions pipeline for Terraform with fmt, validate, tflint, checkov, plan, approval gates, and least-privilege OIDC.
```

Security and policy:

```text
/platform-skills:zizmor audit every workflow in this repo. Show me template injection, credential persistence, unpinned uses, and over-broad permissions, ranked by severity.
```

```text
/platform-skills:kingfisher scan this repo's Git history for leaked secrets. Tell me which findings are confirmed live vs. just candidates, and set up a baseline so future PRs only fail on new ones.
```

```text
/platform-skills:kubescape ci fail PRs that add high-severity Kubernetes misconfigurations under k8s/, without failing on existing debt.
```

```text
Review this IAM policy for least privilege. Flag wildcard actions, wildcard resources, missing conditions, and safer alternatives.
```

Migrations:

```text
/platform-skills:gateway-api assess our ingress-nginx usage. List every annotation by namespace, classify what translates automatically, what needs a decision, and what blocks the migration.
```

The more of the real artifact you paste (the manifest, the plan output, the exact error), the more specific the answer.
