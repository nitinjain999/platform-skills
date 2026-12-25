# Install platform-skills

platform-skills is a handbook for platform engineers: 59 command workflows, the reference guides they read, and working examples. You can read [references/](references/) and [examples/](examples/) on GitHub without installing anything. Install it when you want your coding agent to use it.

## Pick your tool

| Tool | What gets installed | How you run a skill |
|---|---|---|
| [Claude Code](#claude-code) | A plugin from this repository's marketplace | `/platform-skills:<name>` |
| [GitHub Copilot in VS Code](#github-copilot) | A skills folder in your project | `/platform-skills-<name>` |
| [Copilot CLI](#copilot-cli) | The same skills folder | `/platform-skills-<name>` |
| [Copilot cloud agent](#copilot-cloud-agent) | The same skills folder, committed | Copilot picks the skill from its description |
| [Cursor](#cursor) | The same skills folder, plus rules | `/platform-skills-<name>` |
| [Codex](#codex) | The same skills folder | `$platform-skills-<name>` |

Every tool except Claude Code installs from a clone, with `install.sh`. The script needs `bash`, `git` and `python3`. On Windows, run it from WSL.

```bash
git clone https://github.com/nitinjain999/platform-skills.git
cd platform-skills
```

[COMMANDS.md](COMMANDS.md) describes every command. The router skill, `platform-skills`, picks one for you when you describe the problem in plain words.

## Claude Code

Install:

```bash
claude plugin marketplace add nitinjain999/platform-skills
claude plugin install platform-skills@platform-skills
```

Inside a session the same two steps are `/plugin marketplace add nitinjain999/platform-skills` and `/plugin install platform-skills@platform-skills`.

Verify:

```bash
claude plugin list
# platform-skills  v2.1.0  enabled
```

Run a first command in your project:

```text
/platform-skills:preflight .
```

Claude Code asks for five optional settings when the plugin is enabled: GitOps engine, primary cloud, AWS CLI profile naming, required tag keys and GitHub organisation. None is a secret. Change them later with `claude plugin configure platform-skills@platform-skills`.

The marketplace has a second, optional plugin. `platform-guardrails` adds hooks for `self-improve` session capture and the `ai-governance` policy gate:

```bash
claude plugin install platform-guardrails@platform-skills
```

Update:

```bash
claude plugin marketplace update platform-skills
claude plugin update platform-skills@platform-skills
```

Uninstall:

```bash
claude plugin uninstall platform-skills@platform-skills
claude plugin marketplace remove platform-skills
```

To try a clone with your own edits for one session, without installing it, run `claude --plugin-dir /path/to/platform-skills`.

## GitHub Copilot

Copilot reads [Agent Skills](https://agentskills.io) from a folder in your project. One install covers VS Code, Copilot CLI and the cloud agent.

```bash
./install.sh --skills --copilot --target /path/to/your-project
```

`--skills` writes `.agents/skills/platform-skills-<name>/SKILL.md` for every skill, with the reference guides, examples and scripts that skill names copied beside it. The names carry a `platform-skills-` prefix because Copilot does not namespace project skills, and a bare `debug` or `commit` could clash with one of yours. A guide that only another guide mentions is not copied; read it in this repository.

`--copilot` writes `.github/copilot-instructions.md`, a short set of baseline rules (least privilege, pinned actions, probes and resource limits) that Copilot applies to every chat in the repository. It is optional. An existing file is saved as `.bak.<random>` first, and earlier backups are kept.

Commit both so your team and the cloud agent get them:

```bash
cd /path/to/your-project
git add .agents/skills .github/copilot-instructions.md
git commit -m "chore: add platform-skills for Copilot"
```

### VS Code

Skills load in agent mode. Open the Chat view (`Ctrl+Alt+I` on Windows and Linux, `Ctrl+Cmd+I` on macOS) and type `/`. The list shows the skills as `/platform-skills-...`. You can also run `Chat: Open Customizations` from the Command Palette and open Skills.

First command:

```text
/platform-skills-preflight .
```

Copilot also loads a skill by itself when your request matches its description, so "why is my Flux Kustomization stuck NotReady?" works without the slash command.

GitHub lists agent skills as supported in Visual Studio and in preview in JetBrains IDEs. Both read `.github/copilot-instructions.md`.

### Copilot CLI

Install the CLI if you do not have it (`npm install -g @github/copilot`, Node.js 22 or later; [other installers](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli)). Then start it in your project:

```bash
cd /path/to/your-project
copilot
```

Verify inside the session:

```text
/skills list
```

Run `/skills reload` if the session was already open when you installed. First command:

```text
Use the /platform-skills-preflight skill on this repository.
```

### Copilot cloud agent

The cloud agent works from the repository on GitHub, so the skills folder has to be committed and pushed. Check that it is:

```bash
git ls-files .agents/skills | head -3
```

GitHub's docs describe no slash command for the cloud agent. Copilot reads each skill's description and loads the one that fits the task, so describe the work in the issue or prompt:

```text
Run a production-readiness preflight on k8s/ and open a pull request with the fixes.
```

### Other locations

Copilot also reads `.github/skills/`, and GitHub's docs name that folder for Copilot code review. To install there:

```bash
./install.sh --skills --skills-dir .github/skills --target /path/to/your-project
```

For every project on your machine, render into your personal folder. Copilot reads `~/.copilot/skills/` and `~/.agents/skills/`:

```bash
bash scripts/render-skills.sh ~/.copilot/skills
```

Install to one location. A skill found twice is listed twice in VS Code, and Copilot CLI keeps only the first copy it finds.

Personal instructions for every repository go in `~/.copilot/copilot-instructions.md`. Copy `.github/copilot-instructions.md` there only if you have no such file yet, because the copy replaces it.

### Update and uninstall

To update, pull the clone, run the same `install.sh` command again and commit. It replaces the `platform-skills*` folders and leaves your other skills alone.

To uninstall:

```bash
rm -rf .agents/skills/platform-skills .agents/skills/platform-skills-*
rm .github/copilot-instructions.md
```

## Cursor

```bash
./install.sh --skills --cursor --target /path/to/your-project
```

`--skills` writes the same `.agents/skills/` folder Copilot uses, which Cursor reads too. In Agent chat, type `/` and search for `platform-skills` to verify, then run:

```text
/platform-skills-preflight .
```

`--cursor` copies project rules into `.cursor/rules/`: `platform-skills.mdc` always applies, and `kubernetes.mdc`, `terraform.mdc` and `keda.mdc` apply to matching files. It also copies `.cursorrules`, the older single-file format; Cursor's current docs describe only `.cursor/rules/*.mdc`. Commit the files to share them.

To uninstall, delete the skills folders as shown for Copilot, then:

```bash
rm .cursorrules .cursor/rules/platform-skills.mdc .cursor/rules/kubernetes.mdc \
   .cursor/rules/terraform.mdc .cursor/rules/keda.mdc
```

## Codex

```bash
./install.sh --skills --target /path/to/your-project
```

Codex reads `.agents/skills/` from the working directory up to the repository root. Run `/skills` to verify. Mention a skill with `$`:

```text
$platform-skills-preflight check this repository
```

For every project, render into your user folder instead:

```bash
bash scripts/render-skills.sh ~/.agents/skills
```

`./install.sh --codex` is the older, single-skill install. It links the whole clone to `${CODEX_HOME:-$HOME/.codex}/skills/platform-skills`, where the root `SKILL.md` is the router and `agents/openai.yaml` sets its display name and default prompt. You call it as `$platform-skills`. Codex still reads that folder for backward compatibility, and its docs name `~/.agents/skills` as the user location. Remove it with `rm "${CODEX_HOME:-$HOME/.codex}/skills/platform-skills"`.

## What only the Claude Code plugin has

| Claude Code plugin | Copilot, Cursor and Codex |
|---|---|
| Commands are named `/platform-skills:<name>` | `/platform-skills-<name>` in VS Code, Copilot CLI and Cursor, `$platform-skills-<name>` in Codex. The cloud agent picks a skill from its description. |
| User config: the five settings listed under Claude Code | Nothing to set. The rendered skills leave those values empty, so a skill detects the value or asks you. |
| Hooks, in the `platform-guardrails` plugin | Not installed. For Copilot, `/platform-skills-ai-governance` writes the hook files into your repository under `.github/hooks/`. |
| The `platform-bulk-reader` subagent ships with the plugin | Not shipped. `/platform-skills-token-optimizer setup` copies the Copilot agent files into `.github/agents/`. |
| `$ARGUMENTS` in a skill is replaced with what you typed | The word stays in the text, and the rendered skill opens with a note that says what it stands for. |

## Claude plugin directory

The Claude plugin directory lists the handbook as six plugins, split by domain. They carry the skills and the reference guides, without scripts or examples.

| Plugin | Skills |
|---|---|
| `platform-kubernetes` | `kubernetes` `debug` `helmchart` `karpenter` `keda` `gateway-api` `linkerd` `openshift` `cluster-upgrade` `backup-dr` `linux` `cert-manager` |
| `platform-gitops` | `fluxcd` `gitops` `argocd` `progressive-delivery` `renovate` `terraform` `commit` |
| `platform-security` | `pr-review` `kyverno` `opa` `supply-chain` `kubescape` `kubescape-operator` `trivy` `checkov` `runtime-security` `secrets` `compliance` |
| `platform-cicd` | `github-actions` `composite-actions` `zizmor` `triage` `preflight` `kingfisher` `gitlab-ci` |
| `platform-cloud-ops` | `aws` `mcp` `azure` `gcp` `finops` `observability` `datadog` `dynatrace` `dora` `chaos` `incident-response` |
| `platform-devex` | `start` `awesome-docs` `document` `product` `dockerfile` `dev-setup` |

Commands there are named `/<plugin>:<skill>`, for example `/platform-kubernetes:keda`. They run no script: where the full plugin runs a bundled one, such as the `triage` helper, the directory edition uses plain commands instead.

The full plugin, installed from this repository's marketplace as shown under [Claude Code](#claude-code), has every skill above with its scripts and examples, plus the router and five skills the directory edition leaves out:

- `self-improve`, `token-optimizer` and `ai-governance` install hooks or change agent settings, which a directory plugin may not do.
- `aws-profile` reads your AWS CLI profile configuration, which the directory treats as reading a credential from your machine.
- `setup-agents` renders agent files from templates and a script that only the full plugin carries.

You do not need both.

## First steps

You can type a command or just describe the task. A skill loads by itself when your request matches its description, for example "address the review comments on my pull request" loads `triage`. A skill loaded that way asks before it commits, pushes, posts to a pull request or changes a cluster, a cloud account or agent settings.

Run `start` in a repository: it reads the tracked files and proposes the three to five commands worth running first. Or go straight to `preflight` on a folder you know, or give `debug` a symptom. Then ask about real work. The answers get better when you include:

- the file or manifest itself
- the exact error text
- the cluster, cloud and environment
- the end state you want

This is too vague to answer well:

```text
How do I fix my Flux reconciliation?
```

This gets a useful answer:

```text
My Flux Kustomization `apps` is stuck NotReady with "context deadline exceeded".
I merged 20 minutes ago. Here is `flux get kustomizations -A`:
[paste output]
```

The handbook assumes each change belongs to one layer. Say which one you are working in:

| Layer | Owns |
|---|---|
| Terraform | Cloud resources, cluster bootstrap, IAM, networking, secrets backends |
| Kubernetes or OpenShift | Workload specs, RBAC, network policy, resource limits |
| Flux or Argo CD | In-cluster state, Helm releases, promotion between environments |
| GitHub Actions | CI validation, artifact publishing, promotion triggers |

Use Flux or Argo CD for a given boundary, never both. Terraform bootstraps the cluster and the GitOps tool reconciles what runs in it.

More prompts to try:

```text
Review this Deployment for production readiness: security context, resource limits, probes.
```

```text
Review this Terraform IAM policy for wildcard actions and SOC 2 gaps.
```

```text
Review this GitHub Actions workflow for OIDC, least privilege and unpinned actions.
```

[COMMANDS.md](COMMANDS.md) has the modes and example prompts for every command. Examples under [examples/](examples/) are starting points to adapt, so review them before they reach production.

## Troubleshooting

`claude plugin install` says the plugin is not found. Add the marketplace first: `claude plugin marketplace add nitinjain999/platform-skills`.

A skill is missing from the `/` list in VS Code. Check that `.agents/skills/` is at the root of the folder you opened, then start a new chat. VS Code does not load a skill whose folder name differs from the `name` in its `SKILL.md`, so do not rename the folders.

A skill is missing in Copilot CLI. Run `/skills reload`, then `/skills list`.

Copilot ignores `.github/copilot-instructions.md`. The file has to be in `.github/` at the repository root. In Copilot CLI, start a new session after you change it.

Cursor rules do not apply. Rule files must end in `.mdc` and sit in `.cursor/rules/` at the workspace root.

A skill does not load by itself in Claude Code. Ask "What skills are available?": if the skill is listed without its description, the listing is over its budget, which Claude Code sets at 1% of the context window and trims by dropping the descriptions of the skills you use least. Disable plugins you do not use, or raise `skillListingBudgetFraction` in your settings (see the [Claude Code skills documentation](https://code.claude.com/docs/en/skills)). Typing the command always works.

Answers are generic. Paste the manifest, plan output or error instead of describing it.

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
