# Platform Cloud and Operations

Cloud and operations workflows for platform engineers: AWS (CloudFront, WAF, Lambda@Edge, IAM, IRSA), Azure (Workload Identity, AKS, tagging, RBAC), Google Cloud (GKE, Workload Identity Federation, IAM; preview), FinOps (Infracost, cost tags, OpenCost), observability, Datadog, Dynatrace, DORA metrics, chaos engineering and incident response (preview). Every answer includes blast radius, validation steps and a rollback plan.

This is one of six plugins that split the platform-skills handbook by domain for the Claude plugin directory.

## How it works

The plugin is skills and the reference guides they read. It ships no hooks, no MCP servers, no agents and no scripts, and it starts no background process. Installing it changes no Claude Code setting. A skill acts only when you run it: it reads your repository, runs the CLIs you already use and, where the workflow is a generator, writes the files you asked for in your project.

- **Slash commands.** Each command below is an interactive workflow: it asks a few questions, then diagnoses, generates or reviews.
- **Reference guides.** `references/` holds the guides the skills read. A guide or example the plugin does not carry is linked to its page in the source repository.

## What it runs, sends and fetches

- **Commands go through Claude Code's Bash tool**, so your permission settings apply to each one. Skills run the CLIs you already use, such as `kubectl`, `helm`, `flux`, `terraform`, `gh`, `aws` and `az`, against the context, profile or account you have selected.
- **Authentication uses the session you already have.** CLIs use their configured profile or login. Skills do not read credential files, print secret values or extract tokens from your machine. Where an example needs a key, it shows a placeholder such as `YOUR_API_KEY`.
- **No script is shipped, downloaded or run.** Where the full plugin runs a bundled script, this plugin gives the plain commands instead. Where a step needs an example file this plugin does not carry, the agent writes it into your repository from the skill and its guide, shows it to you before saving it, and links the published example for you to compare.
- **Tools are installed by you.** Where a workflow needs a tool, the skill checks for it and links to that tool's own install instructions.
- **Some steps name a command of the full plugin.** A command whose prefix is `platform-skills`, not this plugin's name, belongs to a skill only the full plugin carries. Without the full plugin, skip that step. Those skills are:
  `ai-governance`, `aws-profile`, `mcp`, `platform-skills`, `self-improve`, `setup-agents`, `token-optimizer`.
- **Pull request comments are posted only when you run the workflow**, with `gh`, as the account you are signed in with.

## Configuration

This plugin asks only for the settings its own skills read, and some of the six ask for none. Each is optional and none is secret: the GitOps engine (`flux`, `argocd` or `none`), the primary cloud, or the tag keys every resource must carry. A skill uses one to choose a default for examples and printed commands. Do not put a secret in a setting.

## Commands

Each skill keeps only `name` and `description` in its frontmatter here, so no argument hint shows while you type. The arguments each command takes are listed in [COMMANDS.md](https://github.com/nitinjain999/platform-skills/blob/main/COMMANDS.md).

- `/platform-cloud-ops:aws`: Build and review AWS CloudFront, WAF, Lambda@Edge, Firewall Manager and Organizations SCPs.
- `/platform-cloud-ops:azure`: Set up and review Azure Workload Identity, GitHub Actions OIDC, required tags, AKS and RBAC scope.
- `/platform-cloud-ops:chaos`: Design, run and debug chaos experiments on Kubernetes with Litmus Chaos or Chaos Mesh.
- `/platform-cloud-ops:datadog`: Set up and troubleshoot Datadog: Agent on Kubernetes, APM, monitors, dashboards, SLOs and LLM Observability.
- `/platform-cloud-ops:dora`: Instrument, chart, benchmark and debug DORA delivery metrics with GitHub Actions, Prometheus and Grafana.
- `/platform-cloud-ops:dynatrace`: Deploy and query Dynatrace: Operator and OneAgent on Kubernetes, custom spans, alerting, SLOs and dashboards.
- `/platform-cloud-ops:finops`: Estimate Terraform cost with Infracost, allocate cluster cost with OpenCost and enforce required cost tags.
- `/platform-cloud-ops:gcp`: Preview: decide and debug Google Cloud GKE, keyless identity and IAM.
- `/platform-cloud-ops:incident-response`: Preview: run a live production incident from first alert to blameless postmortem.
- `/platform-cloud-ops:observability`: Add logs, Prometheus metrics and OpenTelemetry traces to a service, plus Grafana dashboards, alerts and SLOs.

## The other plugins

- **Platform Kubernetes** (`platform-kubernetes`): backup-dr, cert-manager, cluster-upgrade, debug, gateway-api, helmchart, karpenter, keda, kubernetes, linkerd, linux, openshift
- **Platform GitOps** (`platform-gitops`): argocd, commit, fluxcd, gitops, progressive-delivery, renovate, terraform
- **Platform Security** (`platform-security`): checkov, compliance, kubescape, kubescape-operator, kyverno, opa, pr-review, runtime-security, secrets, supply-chain, trivy
- **Platform CI/CD** (`platform-cicd`): composite-actions, github-actions, gitlab-ci, kingfisher, preflight, triage, zizmor
- **Platform Developer Experience** (`platform-devex`): awesome-docs, dev-setup, dockerfile, document, product, start

The full handbook as one plugin, with its scripts, examples and the cross-domain router skill, installs from the project's own marketplace. See the source repository for instructions.

## Source and license

Source, issues and release notes are in the [platform-skills repository](https://github.com/nitinjain999/platform-skills). The plugin collects no data; see the [privacy policy](https://github.com/nitinjain999/platform-skills/blob/main/PRIVACY.md). It is licensed under Apache-2.0; see `LICENSE` and `NOTICE`.
