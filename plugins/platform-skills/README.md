# Platform Skills

Production-grade platform engineering workflows for Claude Code: Kubernetes, GitOps with Flux CD and Argo CD, Terraform, GitHub Actions, AWS, Azure, OpenShift, secrets, policy as code, supply chain security, observability and incident practice. Every answer includes the blast radius, validation steps and a rollback plan.

## How it works

The plugin is skills, reference guides and examples. It has no hooks and no MCP servers, starts no background process and changes no Claude Code setting.

- **Router skill.** `platform-skills` activates when you work on platform infrastructure and sends Claude to the matching reference guide.
- **Slash commands.** Each command below is an interactive workflow: it asks a few questions, then diagnoses, generates or reviews.
- **Subagent.** `platform-bulk-reader` answers one read-only discovery question across many files, with the Read, Grep and Glob tools only.
- **Bundled files.** `references/` holds the guides the skills read, `examples/` the manifests, Terraform, workflows and scripts they adapt, and `assets/` the templates that `setup-agents` renders.

## What it runs, sends and fetches

- **Commands go through Claude Code's Bash tool**, so your permission settings apply to each one. Skills run the CLIs you already use, such as `kubectl`, `helm`, `flux`, `terraform`, `gh`, `aws` and `az`, against the context, profile or account you have selected.
- **`triage` runs a bundled helper**, `examples/triage/scripts/triage_helper.py`, with your `python3`.
- **Authentication uses the service you select.** CLIs use their configured profile or session; tools such as `zizmor` and `trivy` can use a service-specific variable you exported. Direct API examples use a key you supplied for that service. Skills must not extract Claude Code login credentials, read raw credential caches, or print secret values into the conversation. AWS profile checks use configuration metadata and STS; TTL is `unknown` unless you share an expiration timestamp without credentials.
- **Pull request comments are posted only when you run the workflow.** `triage` and `pr-review` reply and resolve review threads with `gh`, as the account you are signed in with.
- **Installs happen only on request.** Workflows that install a tool, such as the Kubescape CLI or a Helm chart, do it when you ask, through commands you approve. Nothing is downloaded when the plugin loads.

## Configuration

All settings are optional and none is secret: the GitOps engine (`flux`, `argocd` or `none`), the primary cloud, your AWS CLI profile naming pattern, the tag keys every resource must carry, and your GitHub organisation. Skills use them to choose defaults for examples and printed commands.

Configure service authentication in the selected CLI or tool before using its workflow. Do not put a secret in these settings: Claude Code substitutes only non-sensitive `userConfig` values into skill text; sensitive values are available to configured server and hook processes instead. See the [plugin configuration reference](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value). This plugin has no server or hook process to receive a sensitive option.

## Commands

- `/platform-skills:ai-governance`: Generate policy gates for AI coding agents: hooks that deny protected edits and risky commands, plus a merge check.
- `/platform-skills:argocd`: Preview: design, secure, debug and roll back Argo CD Applications, AppProjects and ApplicationSets.
- `/platform-skills:awesome-docs`: Generate, convert and maintain Markdown documents with animated, GitHub-safe SVG diagrams.
- `/platform-skills:aws`: Build and review AWS CloudFront, WAF, Lambda@Edge, Firewall Manager and Organizations SCPs.
- `/platform-skills:aws-profile`: Find, check and switch the AWS CLI profile your MCP servers use (SSO, Granted, role chains).
- `/platform-skills:azure`: Set up and review Azure Workload Identity, GitHub Actions OIDC, required tags, AKS and RBAC scope.
- `/platform-skills:backup-dr`: Back up and restore Kubernetes workloads with Velero, and prove recovery works with restore drills.
- `/platform-skills:cert-manager`: Preview: issue, renew and debug TLS certificates on Kubernetes with cert-manager.
- `/platform-skills:chaos`: Design, run and debug chaos experiments on Kubernetes with Litmus Chaos or Chaos Mesh.
- `/platform-skills:checkov`: Scan Terraform source and plans for security misconfigurations with Checkov, then fix or baseline the findings.
- `/platform-skills:cluster-upgrade`: Plan, run and roll back a Kubernetes minor-version upgrade, EKS first.
- `/platform-skills:commit`: Write Conventional Commits messages from a git diff or staged changes that explain why the change was made.
- `/platform-skills:compliance`: Map Terraform to SOC 2 Trust Services Criteria: gaps, controls, audit evidence, remediation.
- `/platform-skills:composite-actions`: Generate, review, harden, test and publish composite GitHub Actions.
- `/platform-skills:datadog`: Set up and troubleshoot Datadog: Agent on Kubernetes, APM, monitors, dashboards, SLOs and LLM Observability.
- `/platform-skills:debug`: Troubleshoot any platform symptom: classify the layer, gather evidence, find the cause, propose a fix and rollback.
- `/platform-skills:dev-setup`: Preview: get a fresh clone to a working dev environment with pinned tools, a dev container and a kind cluster.
- `/platform-skills:dockerfile`: Preview: write, review, harden, slim and debug Dockerfiles and image builds.
- `/platform-skills:document`: Generate and validate code documentation: docstrings, JSDoc, OpenAPI specs, docs sites and developer guides.
- `/platform-skills:dora`: Instrument, chart, benchmark and debug DORA delivery metrics with GitHub Actions, Prometheus and Grafana.
- `/platform-skills:dynatrace`: Deploy and query Dynatrace: Operator and OneAgent on Kubernetes, custom spans, alerting, SLOs and dashboards.
- `/platform-skills:finops`: Estimate Terraform cost with Infracost, allocate cluster cost with OpenCost and enforce required cost tags.
- `/platform-skills:fluxcd`: Flux CD entry point: routes a Flux problem to a live debug trace, a repo audit or a Helm chart review.
- `/platform-skills:gateway-api`: Migrate from the retired ingress-nginx controller to Kubernetes Gateway API with Envoy Gateway, and debug routes.
- `/platform-skills:gcp`: Preview: decide and debug Google Cloud GKE, keyless identity and IAM.
- `/platform-skills:github-actions`: Design, review, harden and debug GitHub Actions workflows: OIDC, SHA pinning, token permissions.
- `/platform-skills:gitlab-ci`: Preview: write, review, secure and debug GitLab CI/CD pipelines in .gitlab-ci.yml.
- `/platform-skills:gitops`: Debug live GitOps failures in Flux CD or Argo CD and audit a GitOps repository read-only.
- `/platform-skills:helmchart`: Scaffold, lint, review, security-audit and test Helm charts, and check that a helm upgrade is safe.
- `/platform-skills:incident-response`: Preview: run a live production incident from first alert to blameless postmortem.
- `/platform-skills:karpenter`: Design, debug, review and upgrade Karpenter node autoscaling on EKS.
- `/platform-skills:keda`: Design, debug and review KEDA event-driven autoscaling with ScaledObject and ScaledJob.
- `/platform-skills:kingfisher`: Find leaked secrets with Kingfisher, show which are still live and guide revoking them.
- `/platform-skills:kubernetes`: Scaffold namespace baselines, fix RBAC errors, harden workloads and debug failing pods on Kubernetes.
- `/platform-skills:kubescape`: Scan Kubernetes manifests, Helm charts or a cluster against NSA, MITRE or CIS with the Kubescape CLI.
- `/platform-skills:kubescape-operator`: Install and run the Kubescape operator for continuous in-cluster posture, CVE relevancy and runtime detection.
- `/platform-skills:kyverno`: Write, test, audit, debug and migrate CEL-based Kyverno admission policies.
- `/platform-skills:linkerd`: Diagnose Linkerd service mesh problems: proxy injection, mTLS, authorization policy, routing and multi-cluster.
- `/platform-skills:linux`: Diagnose Linux hosts and networks: DNS, load balancers, VPC routing, systemd, disk, cgroups and sysctl tuning.
- `/platform-skills:mcp`: Build, review and debug MCP (Model Context Protocol) servers and clients.
- `/platform-skills:observability`: Add logs, Prometheus metrics and OpenTelemetry traces to a service, plus Grafana dashboards, alerts and SLOs.
- `/platform-skills:opa`: Write, test, lint, explain and debug OPA Rego policies that Conftest runs on Terraform and Kubernetes files.
- `/platform-skills:openshift`: Debug OpenShift SCC rejections, set up Route TLS, run OpenShift GitOps and check cluster upgrades.
- `/platform-skills:pr-review`: Review an infrastructure pull request for cost, drift, ownership, SOC 2, deprecated APIs and rollback risk.
- `/platform-skills:preflight`: Production-readiness check of a folder, repository or file before merge or deploy.
- `/platform-skills:product`: Product thinking for platform work: friction audits, RFCs, ADRs, incident updates, postmortems, capacity and cost.
- `/platform-skills:progressive-delivery`: Canary releases with Flagger on Flux: shift traffic in steps, gate on metrics, promote or roll back automatically.
- `/platform-skills:renovate`: Generate renovate.json for the dependency files in a repo, plus a CI workflow and pre-commit hook that validate it.
- `/platform-skills:runtime-security`: Detect threats inside running containers at the syscall level with Falco: install, write rules, route alerts.
- `/platform-skills:secrets`: Set up, debug, rotate and audit Kubernetes secrets with External Secrets or Sealed Secrets.
- `/platform-skills:self-improve`: Set up and run a .learnings/ workspace and its capture hook: log errors and lessons, recall them, promote them to rules.
- `/platform-skills:setup-agents`: Scaffold AI agent files for a repository: AGENTS.md, CLAUDE.md, Copilot and Cursor configs, from a scan and interview.
- `/platform-skills:start`: Start here: reads the repository's tracked files and proposes the three to five commands to run first, with evidence.
- `/platform-skills:supply-chain`: Secure container builds in CI: Cosign keyless signing, Syft SBOMs, CVE gates and SLSA provenance.
- `/platform-skills:terraform`: Review Terraform code or a plan for validation failures, blast radius, IAM risk and state impact.
- `/platform-skills:token-optimizer`: Route broad repository discovery to a cheaper worker model through each client's native subagents and a read hook.
- `/platform-skills:triage`: Triage PR review comments: classify each, fix the valid ones, draft replies (the full plugin posts them).
- `/platform-skills:trivy`: Scan container images, filesystems, git repositories and SBOMs for CVEs, secrets and license violations with Trivy.
- `/platform-skills:zizmor`: Audit GitHub Actions workflows for security findings with zizmor, then fix, triage or gate them in CI.

## Source and license

Source, issues and release notes are at https://github.com/nitinjain999/platform-skills. The plugin is licensed under Apache-2.0; see `LICENSE` and `NOTICE`.
