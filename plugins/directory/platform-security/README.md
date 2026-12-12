# Platform Security

Security and policy workflows for platform engineers: PR review, Kyverno, OPA, supply chain security (Cosign, SBOM, SLSA), Kubescape posture and operator, Trivy, Checkov, Falco runtime security, Kubernetes secrets (ESO, Sealed Secrets, rotation) and SOC 2 compliance. Every answer includes blast radius, validation steps and a rollback plan.

This is one of six plugins that split the platform-skills handbook by domain for the Claude plugin directory.

## How it works

The plugin is skills and the reference guides they read. It ships no hooks, no MCP servers, no agents and no scripts, and it starts no background process. Installing it changes no Claude Code setting. A skill acts only when you run it: it reads your repository, runs the CLIs you already use and, where the workflow is a generator, writes the files you asked for in your project.

- **Slash commands.** Each command below is an interactive workflow: it asks a few questions, then diagnoses, generates or reviews.
- **Reference guides.** `references/` holds the guides the skills read. A guide or example the plugin does not carry is linked to its page in the source repository.

## What it runs, sends and fetches

- **Commands go through Claude Code's Bash tool**, so your permission settings apply to each one. Skills run the CLIs you already use, such as `kubectl`, `helm`, `flux`, `terraform`, `gh`, `aws` and `az`, against the context, profile or account you have selected.
- **Authentication uses the session you already have.** CLIs use their configured profile or login. Skills do not read credential files, print secret values or extract tokens from your machine. Where an example needs a key, it shows a placeholder such as `YOUR_API_KEY`.
- **Scripts are never downloaded.** A few workflows copy or run a script from the source repository. The plugin does not ship those scripts: the skill asks for the path of your own clone of the repository and stops if you have none.
- **Tools are installed by you.** Where a workflow needs a tool, the skill checks for it and links to that tool's own install instructions.
- **Some steps name a command of the full plugin.** A command whose prefix is `platform-skills`, not this plugin's name, belongs to a skill only the full plugin carries. Without the full plugin, skip that step. Those skills are:
  `ai-governance`, `aws-profile`, `platform-skills`, `self-improve`, `setup-agents`, `token-optimizer`.
- **Pull request comments are posted only when you run the workflow**, with `gh`, as the account you are signed in with.

## Configuration

All settings are optional and none is secret: the GitOps engine (`flux`, `argocd` or `none`), the primary cloud, your AWS CLI profile naming pattern, the tag keys every resource must carry, and your GitHub organisation. Skills use them to choose defaults for examples and printed commands. Do not put a secret in these settings.

## Commands

- `/platform-security:checkov`: Scan Terraform source and plans for security misconfigurations with Checkov, then fix or baseline the findings.
- `/platform-security:compliance`: Map Terraform to SOC 2 Trust Services Criteria: gaps, controls, audit evidence, remediation.
- `/platform-security:kubescape`: Scan Kubernetes manifests, Helm charts or a cluster against NSA, MITRE or CIS with the Kubescape CLI.
- `/platform-security:kubescape-operator`: Install and run the Kubescape operator for continuous in-cluster posture, CVE relevancy and runtime detection.
- `/platform-security:kyverno`: Write, test, audit, debug and migrate CEL-based Kyverno admission policies.
- `/platform-security:opa`: Write, test, lint, explain and debug OPA Rego policies that Conftest runs on Terraform and Kubernetes files.
- `/platform-security:pr-review`: Review an infrastructure pull request for cost, drift, ownership, SOC 2, deprecated APIs and rollback risk.
- `/platform-security:runtime-security`: Detect threats inside running containers at the syscall level with Falco: install, write rules, route alerts.
- `/platform-security:secrets`: Set up, debug, rotate and audit Kubernetes secrets with External Secrets or Sealed Secrets.
- `/platform-security:supply-chain`: Secure container builds in CI: Cosign keyless signing, Syft SBOMs, CVE gates and SLSA provenance.
- `/platform-security:trivy`: Scan container images, filesystems, git repositories and SBOMs for CVEs, secrets and license violations with Trivy.

## The other plugins

- **Platform Kubernetes** (`platform-kubernetes`): backup-dr, cluster-upgrade, debug, gateway-api, helmchart, karpenter, keda, kubernetes, linkerd, linux, openshift
- **Platform GitOps** (`platform-gitops`): argocd, commit, fluxcd, gitops, progressive-delivery, renovate, terraform
- **Platform CI/CD** (`platform-cicd`): composite-actions, github-actions, kingfisher, preflight, triage, zizmor
- **Platform Cloud and Operations** (`platform-cloud-ops`): aws, azure, chaos, datadog, dora, dynatrace, finops, gcp, incident-response, mcp, observability
- **Platform Developer Experience** (`platform-devex`): awesome-docs, document, product, start

The full handbook as one plugin, with its scripts, examples and the cross-domain router skill, installs from the project's own marketplace. See the source repository for instructions.

## Source and license

Source, issues and release notes are at https://github.com/nitinjain999/platform-skills. The plugin is licensed under Apache-2.0; see `LICENSE` and `NOTICE`.
