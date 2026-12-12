# Platform Skills

[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)
[![Version](https://img.shields.io/badge/Version-v2.0.1-0e1117)](CHANGELOG.md)
[![Domains](https://img.shields.io/badge/Domains-77-4c8eda)](references/)
[![Commands](https://img.shields.io/badge/Commands-59-e87c2b)](skills/)
[![Examples](https://img.shields.io/badge/Examples-39-6f42c1)](examples/)
[![Editors](https://img.shields.io/badge/Editors-VSCode%20%7C%20Cursor%20%7C%20Copilot-2ea44f)](INSTALLATION.md)
[![GitHub Stars](https://img.shields.io/github/stars/nitinjain999/platform-skills?style=flat&label=Stars&color=0e1117)](https://github.com/nitinjain999/platform-skills/stargazers)
[![Tessl Registry](https://img.shields.io/badge/Tessl-nitinjain999%2Fplatform--skills-6366f1)](https://tessl.io/registry/nitinjain999/platform-skills)
[![Skill Check](https://img.shields.io/badge/SkillCheck-Validated-brightgreen)](tests/validate-skill.sh)

Platform Skills is a handbook for platform engineering, packaged as skills for AI coding agents. It covers Kubernetes, GitOps with Flux CD and Argo CD, Terraform, GitHub Actions, AWS, Azure, policy and supply chain security, and observability. Each skill is a workflow: it asks a few questions, then diagnoses, generates or reviews, and the answer includes the blast radius, validation steps and a rollback plan.

It is for platform, DevOps, SRE and cloud engineers who work in Claude Code, GitHub Copilot, Cursor or Codex. Without an agent, [references/](references/) and [examples/](examples/) still read as a plain handbook on GitHub.

## Install

Claude Code:

```bash
claude plugin marketplace add nitinjain999/platform-skills
claude plugin install platform-skills@platform-skills
```

GitHub Copilot (VS Code, Copilot CLI and the cloud agent), from a clone:

```bash
git clone https://github.com/nitinjain999/platform-skills.git
cd platform-skills
./install.sh --skills --copilot --target /path/to/your-project
```

Cursor, Codex, updates, uninstall and troubleshooting are in [INSTALLATION.md](INSTALLATION.md).

## Try these first

You do not have to type a command. Say what you need ("address the review comments on my pull request", "pods in payments are crash-looping since the last deploy") and the matching skill loads by itself, in Claude Code and in GitHub Copilot. Each skill's description says when it applies, and every description is kept to 300 characters so the agent's skill listing stays small. When the listing is still too long for the model's context window, the agent drops the descriptions of the skills you use least. Typing the command always works.

Open your agent in a repository that has Kubernetes manifests, Terraform or CI workflows. The names below are the Claude Code ones. In Copilot and Cursor type `/platform-skills-preflight`, and in Codex `$platform-skills-preflight`.

```text
/platform-skills:start
```

`start` reads the repository's tracked files and proposes the three to five commands worth running first, each with the file it saw. It calls no cluster or cloud account and changes nothing.

```text
/platform-skills:preflight . --env prod
```

`preflight` checks every file type it recognises (manifests, Terraform, workflows, Helm charts, Dockerfiles) for production readiness and returns a per-file table with a verdict.

```text
/platform-skills:debug pods in payments are in CrashLoopBackOff since the last deploy
```

`debug` works out which layer the problem is in, collects evidence, then proposes a fix with validation and rollback steps.

```text
/platform-skills:terraform
```

Paste a module or plan output. `terraform` runs fmt, validate, tflint and a security scan, then reviews blast radius, IAM risk and state impact.

```text
/platform-skills:pr-review full 482
```

`pr-review full` checks pull request 482 for cost, environment drift, ownership gaps, SOC 2 impact, deprecated APIs and rollback feasibility.

You can also skip the command and describe the problem: "My Flux Kustomization is stuck NotReady. Walk me from evidence to fix to rollback." The router skill picks the right guide.

If you have nothing to point it at, [examples/demo/](examples/demo/) has six small cases, each with the broken input and the fixed result.

## What it covers

Each name below is a command: `/platform-skills:<name>` in Claude Code. [COMMANDS.md](COMMANDS.md) says what each one does and which arguments it takes.

| Domain | Commands |
|---|---|
| Kubernetes | `kubernetes`, `debug`, `helmchart`, `karpenter`, `keda`, `gateway-api`, `linkerd`, `openshift`, `cluster-upgrade`, `backup-dr`, `linux`, `cert-manager` (preview) |
| GitOps | `fluxcd`, `gitops` (Flux CD and Argo CD), `argocd` (preview), `progressive-delivery`, `renovate`, `terraform`, `commit` |
| Security | `pr-review`, `kyverno`, `opa`, `supply-chain`, `kubescape`, `kubescape-operator`, `trivy`, `checkov`, `runtime-security`, `secrets`, `compliance` |
| CI/CD | `github-actions`, `composite-actions`, `zizmor`, `triage`, `preflight`, `kingfisher`, `gitlab-ci` (preview) |
| Cloud and operations | `aws`, `aws-profile`, `azure`, `gcp` (preview), `mcp`, `finops`, `observability`, `datadog`, `dynatrace`, `dora`, `chaos`, `incident-response` (preview) |
| Developer experience | `start`, `token-optimizer`, `self-improve`, `ai-governance`, `setup-agents`, `awesome-docs`, `document`, `product`, `dockerfile` (preview), `dev-setup` (preview) |

## How it works

The handbook is Markdown plus example files, in four parts:

- `skills/<name>/SKILL.md` is one skill per command. It runs when you type `/platform-skills:<name>`, and the agent can load it on its own when its description matches your task.
- `skills/platform-skills/SKILL.md` is the router. When you have not named a command, it activates on platform work and sends the agent to the right reference guide. The root [SKILL.md](SKILL.md) is a copy of it for the single-skill Codex install, with `agents/openai.yaml` as its metadata.
- `references/` holds the guides the skills read on demand.
- `examples/` holds working manifests, Terraform, workflows and scripts. Skills adapt them, and you can copy them directly.

The Claude Code plugin also ships `agents/platform-bulk-reader.md`, a read-only subagent (Read, Grep and Glob) for discovery across many files.

What runs on your machine:

- The CLIs you already use, such as `kubectl`, `helm`, `flux`, `terraform`, `gh`, `aws` and `az`, against the context or profile you have selected. In Claude Code each command goes through the Bash tool, so your permission settings apply.
- In the full plugin, some skills copy or run a bundled file through `$PLATFORM_SKILLS_HOME`: the `triage` helper `examples/triage/scripts/triage_helper.py` with your `python3`, the Flux audit scripts, the Gateway API layout check and the Velero restore drill among them. Each asks before a step that changes anything. The directory plugins run none of them.
- `triage` and `pr-review` reply on pull request threads with `gh`, as the account you are signed in with, and only after you agree to the reply.

What never happens:

- The plugin itself registers no hooks and no MCP servers, and loading it starts no background process and changes no agent setting. Three skills, `ai-governance`, `token-optimizer` and `self-improve`, write hook settings for Claude Code or GitHub Copilot when you run them and agree; they are not in the directory plugins.
- Nothing is downloaded or installed when it loads.
- Skills do not read credential caches or print secret values. They use the session your CLIs already have.

Ready-made hooks ship only in `platform-guardrails`, a separate optional plugin in the same marketplace. It adds self-improve capture and the ai-governance policy gate, and you install it only if you want them.

The agent sees your cluster only through commands you let it run or output you paste. Tool APIs change, so check the tool's own documentation for the version you run.

## Where it is listed

- This repository is a plugin marketplace. It publishes the full plugin, `platform-skills`, with every skill, reference and example, and the optional `platform-guardrails`.
- The Claude plugin directory lists the handbook as six domain plugins: `platform-kubernetes`, `platform-gitops`, `platform-security`, `platform-cicd`, `platform-cloud-ops` and `platform-devex`. Each one carries its domain's skills and the references they read, without scripts or examples, and its commands run as `/<plugin>:<name>`. Six skills are only in the full plugin: the router, `aws-profile`, `setup-agents`, `self-improve`, `token-optimizer` and `ai-governance`.

## Documentation

- [INSTALLATION.md](INSTALLATION.md): every install path, updates and troubleshooting
- [COMMANDS.md](COMMANDS.md): every command, its arguments and example prompts
- [references/](references/) and [examples/](examples/): the handbook itself
- [Docs site](https://nitinjain999.github.io/platform-skills/): the references and commands as a website
- [docs/TEAM_ROLLOUT.md](docs/TEAM_ROLLOUT.md): rolling it out across a team's repositories
- [CHANGELOG.md](CHANGELOG.md): version history

**Current release: v2.0.1** — 59 commands, 77 domain reference guides, 39 example folders.

Planned: taking the Preview commands to full skills with validated examples, then GCP landing zones, Istio, SOC 2 for Kubernetes, OpenShift operator lifecycle and multi-cloud networking.

## Contributing

Issues and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) has the workflow and the checklist for adding a domain. Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md). Report a vulnerability privately, as [SECURITY.md](SECURITY.md) describes.

Questions go to [GitHub Discussions](https://github.com/nitinjain999/platform-skills/discussions), bugs and gaps to [GitHub Issues](https://github.com/nitinjain999/platform-skills/issues).

When a step in a skill turns out wrong or out of date, the skill says so and offers to report it: it drafts an issue for this repository with your project's names, paths and secrets left out, shows it to you, tells you it is public and posted from your GitHub account, and files it only if you agree.

Contributors ([emoji key](https://allcontributors.org/docs/en/emoji-key)):

<!-- ALL-CONTRIBUTORS-LIST:START - Do not remove or modify this section -->
<!-- prettier-ignore-start -->
<!-- markdownlint-disable -->
<table>
  <tbody>
    <tr>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/nitinjain999"><img src="https://avatars.githubusercontent.com/u/5239798?v=4?s=100" width="100px;" alt="Nitin Jain"/><br /><sub><b>Nitin Jain</b></sub></a><br /><a href="https://github.com/nitinjain999/platform-skills/commits?author=nitinjain999" title="Code">💻</a> <a href="https://github.com/nitinjain999/platform-skills/commits?author=nitinjain999" title="Documentation">📖</a> <a href="#maintenance-nitinjain999" title="Maintenance">🚧</a></td>
      <td align="center" valign="top" width="14.28%"><a href="https://github.com/geetika-sv"><img src="https://avatars.githubusercontent.com/u/148191613?v=4?s=100" width="100px;" alt="geetika-sv"/><br /><sub><b>geetika-sv</b></sub></a><br /><a href="https://github.com/nitinjain999/platform-skills/commits?author=geetika-sv" title="Code">💻</a> <a href="https://github.com/nitinjain999/platform-skills/commits?author=geetika-sv" title="Documentation">📖</a></td>
    </tr>
  </tbody>
</table>
<!-- markdownlint-restore -->
<!-- prettier-ignore-end -->
<!-- ALL-CONTRIBUTORS-LIST:END -->

## License

Apache-2.0. See [LICENSE](LICENSE) for the full text and [NOTICE](NOTICE) for attribution.
