# Platform GitOps

GitOps and delivery workflows for platform engineers: Flux CD (Flux Operator, OCI delivery, HelmRelease and Kustomization troubleshooting), Argo CD (Application, ApplicationSet, AppProject, sync policy; preview), GitOps repository audits, Flagger progressive delivery, Renovate, Terraform and Conventional Commits. Every answer includes blast radius, validation steps and a rollback plan.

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
  `ai-governance`, `aws-profile`, `datadog`, `dynatrace`, `kingfisher`, `mcp`, `platform-skills`, `self-improve`, `setup-agents`, `token-optimizer`.
- **Nothing is posted for you.** Skills that review or triage a pull request, or check one before merge, draft the review, the replies or the report and show them to you. You post them yourself. Scans write their results to files in your project; your own CI can upload them.
- **Pushes go to your own repository only.** Where a workflow ends in a commit, a tag or a revert, it shows the `git push` and runs it only after you say yes.
- **Some tools fetch their own data.** Trivy downloads its vulnerability database when it scans, and Helm, Flux and Argo CD pull the charts and sources your files name. Nothing reaches this project.

## Configuration

This plugin asks for no settings. Where a skill needs your GitOps engine, your primary cloud or the tag keys every resource must carry, it detects them from your repository or cluster, or asks you.

## Commands

Each skill keeps only `name` and `description` in its frontmatter here, so no argument hint shows while you type. The arguments each command takes are listed in [COMMANDS.md](https://github.com/nitinjain999/platform-skills/blob/main/COMMANDS.md).

- `/platform-gitops:argocd`: Preview: design, secure, debug and roll back Argo CD Applications, AppProjects and ApplicationSets.
- `/platform-gitops:commit`: Write Conventional Commits messages from a git diff or staged changes that explain why the change was made.
- `/platform-gitops:fluxcd`: Flux CD entry point: routes a Flux problem to a live debug trace, a repo audit or a Helm chart review.
- `/platform-gitops:gitops`: Debug live GitOps failures in Flux CD or Argo CD and audit a GitOps repository read-only.
- `/platform-gitops:progressive-delivery`: Canary releases with Flagger on Flux: shift traffic in steps, gate on metrics, promote or roll back automatically.
- `/platform-gitops:renovate`: Generate renovate.json for the dependency files in a repo, plus a CI workflow and pre-commit hook that validate it.
- `/platform-gitops:terraform`: Review Terraform code or a plan for validation failures, blast radius, IAM risk and state impact.

## The other plugins

- **Platform Kubernetes** (`platform-kubernetes`): backup-dr, cert-manager, cluster-upgrade, debug, gateway-api, helmchart, karpenter, keda, kubernetes, linkerd, linux, openshift
- **Platform Security** (`platform-security`): checkov, compliance, kubescape, kubescape-operator, kyverno, opa, pr-review, runtime-security, secrets, supply-chain, trivy
- **Platform CI/CD** (`platform-cicd`): composite-actions, github-actions, gitlab-ci, preflight, triage, zizmor
- **Platform Cloud and Operations** (`platform-cloud-ops`): aws, azure, chaos, dora, finops, gcp, incident-response, observability
- **Platform Developer Experience** (`platform-devex`): awesome-docs, dev-setup, dockerfile, document, product, start

The full handbook as one plugin, with its scripts, examples and the cross-domain router skill, installs from the project's own marketplace. See the source repository for instructions.

## Source and license

Source, issues and release notes are in the [platform-skills repository](https://github.com/nitinjain999/platform-skills). The plugin collects no data; see the [privacy policy](https://github.com/nitinjain999/platform-skills/blob/main/PRIVACY.md). It is licensed under Apache-2.0; see `LICENSE` and `NOTICE`.
