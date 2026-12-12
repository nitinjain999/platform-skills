---
title: Using the handbook
description: Install platform-skills, say what you need in plain language, and know what a skill asks before it changes anything.
---

# Using the handbook

Platform Skills adds platform engineering skills to Claude Code and GitHub Copilot. You describe the task in plain language, the matching skill loads by itself, and the answer comes with the blast radius, validation steps and a rollback plan.

This page covers your first five minutes: install, ask, read the answer, and know what happens before anything changes.

## Install

### Claude Code

```bash
claude plugin marketplace add nitinjain999/platform-skills
claude plugin install platform-skills@platform-skills
```

Check that it is there:

```bash
claude plugin list
```

`platform-skills` is listed as enabled. Claude Code asks for a few optional settings when the plugin is enabled, such as your GitOps engine and primary cloud. None is a secret. Change them later with `claude plugin configure platform-skills@platform-skills`.

### GitHub Copilot

One install covers VS Code, Copilot CLI and the cloud agent. It runs from a clone and needs `bash`, `git` and `python3`. On Windows, run it from WSL.

```bash
git clone https://github.com/nitinjain999/platform-skills.git
cd platform-skills
./install.sh --skills --copilot --target /path/to/your-project
```

`--skills` writes the skills to `.agents/skills/` in your project. `--copilot` writes `.github/copilot-instructions.md`, a short set of baseline rules. Commit both so your team and the cloud agent get them:

```bash
cd /path/to/your-project
git add .agents/skills .github/copilot-instructions.md
git commit -m "chore: add platform-skills for Copilot"
```

In VS Code, skills load in agent mode.

Cursor, Codex, updates and uninstall are in [INSTALLATION.md](https://github.com/nitinjain999/platform-skills/blob/main/INSTALLATION.md).

## Say what you need

You do not have to type a command. Open your agent in a repository and describe the task. Each skill has a description that says when it applies, and the agent loads the skill whose description matches your request. This works in Claude Code and in GitHub Copilot.

| You say | Skill that loads |
|---|---|
| "Where do I start in this repository?" | [`start`](/commands/start) |
| "My pod is in CrashLoopBackOff." | [`kubernetes`](/commands/kubernetes) |
| "Something broke and I do not know which layer. Here is the error message." | [`debug`](/commands/debug) |
| "My HelmRelease is not reconciling." | [`fluxcd`](/commands/fluxcd) |
| "My Argo CD application stays OutOfSync." | [`argocd`](/commands/argocd) (Preview) |
| "Review this Terraform module before I run terraform apply." | [`terraform`](/commands/terraform) |
| "Is this ready for production?" | [`preflight`](/commands/preflight) |
| "Review this pull request before merge." | [`pr-review`](/commands/pr-review) |
| "Address the review comments on my PR." | [`triage`](/commands/triage) |
| "My workflow fails with Resource not accessible by integration." | [`github-actions`](/commands/github-actions) |
| "Review this Dockerfile." | [`dockerfile`](/commands/dockerfile) (Preview) |
| "Should this GKE cluster be Autopilot or Standard?" | [`gcp`](/commands/gcp) (Preview) |
| "Did we leak a key? Scan this repository for secrets." | [`kingfisher`](/commands/kingfisher) |
| "Write a Prometheus alert for this service." | [`observability`](/commands/observability) |
| "Production is down and I was just paged." | [`incident-response`](/commands/incident-response) (Preview) |

Each request above is taken from the "Use when" part of that skill's description. Use your own words: the agent matches what you ask against the descriptions, not against fixed phrases.

A question that crosses several tools, with no single skill that fits, goes to the router skill, `platform-skills`. It picks the right guide.

The answer gets better when your request includes:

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

## When to type the command

Typing the command still works and always will. Every skill is also a command:

| Tool | You type |
|---|---|
| Claude Code | `/platform-skills:<name>` |
| GitHub Copilot in VS Code, Copilot CLI | `/platform-skills-<name>` |
| Cursor | `/platform-skills-<name>` |
| Codex | `$platform-skills-<name>` |

GitHub's docs describe no slash command for the Copilot cloud agent. It picks the skill from its description, so describe the work in the issue or prompt.

Type the command when:

- you want one skill in particular
- you want a specific mode, for example `/platform-skills:pr-review full 482`
- your request could fit two skills. The descriptions say which is which: `triage` answers review comments on a pull request, `pr-review` reviews the pull request itself
- a skill did not load by itself

### What the argument hints mean

A command has an argument hint: one line that shows what you can type after the name. Claude Code shows it as you type in the full plugin; the directory plugins leave it out, so use this list there. The Arguments column in [COMMANDS.md](https://github.com/nitinjain999/platform-skills/blob/main/COMMANDS.md) lists the hints. Three of them:

```text
/platform-skills:kubernetes [baseline|rbac|workload|debug] [namespace or manifest path]
/platform-skills:pr-review [cost|drift|ownership|compliance|upgrade|rollback|full] [PR number or diff]
/platform-skills:triage <PR number> <comment ID> [--dry-run] [--no-resolve] | --all <PR number> [--dry-run] [--no-resolve] [--repo OWNER/REPO]
```

Read them like this:

- `[baseline|rbac|workload|debug]` is a list of modes. Pick one. The first argument is usually a mode.
- `[namespace or manifest path]` describes a value you supply in your own words.
- Square brackets mean optional. Leave the arguments off and the command asks what you want to do.
- `<PR number>` in angle brackets is a value the command needs.
- A word that starts with `--`, such as `--dry-run`, is a flag. Type it as written.
- A `|` outside the brackets separates two ways to call the command. `triage` takes one comment, or `--all` for every comment on the pull request.

So these are all valid:

```text
/platform-skills:kubernetes
/platform-skills:kubernetes debug
/platform-skills:pr-review full 482
/platform-skills:preflight . --env prod
```

## Run start first in a repository

```text
/platform-skills:start
```

In Copilot the same skill is `/platform-skills-start`. Asking "where do I start?" loads it too.

`start` reads the repository's tracked files and proposes the three to five commands worth running first, each with the file it saw. It calls no cluster or cloud account and changes nothing.

The answer looks like this:

```text
Found in this repository (312 tracked files):
  Terraform        14 files under infra/, .terraform.lock.hcl present
  Flux CD          clusters/production/, 9 Kustomizations, 6 HelmReleases
  GitHub Actions   5 workflows, 1 composite action
Not found: Helm charts, policies, agent configuration.

Run these first:
  1. /platform-skills:preflight infra/
     Why:  Terraform, Flux and workflow files in one repository.
     Does: checks every file type for production readiness and gives one verdict.
  2. /platform-skills:fluxcd audit
     Why:  clusters/production/ holds 9 Kustomizations and 6 HelmReleases.
     Does: six-phase audit of the GitOps repository, read-only.
  3. /platform-skills:renovate generate
     Why:  provider, chart and action versions are pinned and no renovate.json exists.
     Does: writes a renovate.json for review.
Later: /platform-skills:zizmor scan, /platform-skills:kingfisher scan .
```

It ends with one question, `Run 1 now? (yes, a number, or no)`, and waits. Nothing runs until you answer.

The argument hint is `[path] [what you are trying to do]`. Give a path to narrow the scan. Give a goal and it outranks what the files suggest:

```text
/platform-skills:start infra/ I want to review the Terraform before the next apply
```

If nothing in the repository matches a stack the handbook covers, `start` says so, names the commands that work in any repository, and asks what you are trying to do.

## What a good answer looks like

A skill does not stop at "here is the YAML". Expect four parts, and ask for any that is missing:

1. **Diagnosis.** The evidence it collected and the cause it points to.
2. **Fix.** The exact change, with its blast radius: what it touches and what can break.
3. **Validation.** Commands that show the fix worked.
4. **Rollback.** How to undo the change if validation fails.

A shortened example. You say:

```text
Pods of payments-api in the payments namespace are in CrashLoopBackOff.
```

The `kubernetes` skill loads and answers along these lines.

**Diagnosis.** It starts with read-only evidence:

```bash
kubectl describe pod payments-api-7d9c5b6f4-x2k8q -n payments | grep -A5 "Last State"
kubectl logs payments-api-7d9c5b6f4-x2k8q -n payments --previous
```

`Last State` shows the container was terminated with reason `OOMKilled`. The container needs more memory than its limit of `256Mi` allows, so it is killed and restarted in a loop.

**Fix.** Raise `resources.limits.memory` to `512Mi` in the Deployment manifest. Do not remove the limit. Blast radius: one Deployment in the `payments` namespace. Changing the pod template starts a rolling update, so every `payments-api` pod restarts.

**Validation.**

```bash
kubectl rollout status deployment/payments-api -n payments
kubectl get pod -n payments -l app=payments-api -w
```

The rollout completes and the pods stay `Running`.

**Rollback.**

```bash
kubectl rollout undo deployment/payments-api -n payments
```

This returns the Deployment to the previous revision. If the manifest lives in Git, revert the commit instead.

## What a skill asks before it does

A skill asks before each step that:

- commits or pushes
- posts to a pull request or an issue
- deletes something
- changes a cluster or a host
- changes a cloud account
- changes agent settings

This holds whether you typed the command or the skill loaded by itself.

What else to know:

- Skills run the CLIs you already use, such as `kubectl`, `helm`, `flux`, `terraform`, `gh`, `aws` and `az`, against the context or profile you have selected. Check which one is selected before you say yes.
- In Claude Code each command goes through the Bash tool, so your permission settings apply.
- `triage` and `pr-review` reply on pull request threads with `gh`, as the account you are signed in with, and only after you agree to the reply. To see what `triage` would do without publishing anything, add `--dry-run`.
- Skills do not read credential caches or print secret values.
- The plugin has no hooks and no MCP servers. It starts no background process and changes no agent setting.

## When a skill does not load by itself

Typing the command always works. Do that first if you are in a hurry, then check the cause.

**Claude Code.** Ask "What skills are available?". If the skill is listed without its description, the skill listing is over its budget. Claude Code sets that budget at 1% of the context window and trims it by dropping the descriptions of the skills you use least. Two fixes:

- disable plugins you do not use
- raise `skillListingBudgetFraction` in your settings, as the [Claude Code skills documentation](https://code.claude.com/docs/en/skills) describes

**Copilot in VS Code.** Skills load in agent mode. Type `/` in the Chat view: the skills are listed as `/platform-skills-...`. If one is missing, check that `.agents/skills/` is at the root of the folder you opened, then start a new chat. Do not rename the skill folders. VS Code does not load a skill whose folder name differs from the `name` in its `SKILL.md`.

**Copilot CLI.** Run `/skills reload`, then `/skills list`.

**Copilot cloud agent.** The skills folder has to be committed and pushed. Check with `git ls-files .agents/skills | head -3`.

If the right skill loads but the answer is generic, paste the manifest, plan output or error instead of describing it.

## Report a wrong step

Tools change, and a step in a skill can be wrong or out of date: a removed flag, a renamed field, a broken link, a case it does not cover.

When that happens the skill says so, carries on with the corrected step, and offers once to report it. If you agree, it:

1. drafts an issue for the handbook repository, with your project's names, paths and secrets left out
2. shows you the draft and tells you the issue is public and is posted from your own GitHub account
3. files it with `gh issue create --repo nitinjain999/platform-skills` only after you say yes

If you say no, nothing is sent. You get the draft and can file it yourself at [github.com/nitinjain999/platform-skills/issues](https://github.com/nitinjain999/platform-skills/issues/new/choose).

## Preview commands

These commands were added as Preview in 2.0.0: [`gcp`](/commands/gcp), [`argocd`](/commands/argocd), [`incident-response`](/commands/incident-response), [`dockerfile`](/commands/dockerfile), [`gitlab-ci`](/commands/gitlab-ci), [`cert-manager`](/commands/cert-manager) and [`dev-setup`](/commands/dev-setup). They load and run like every other skill, and their descriptions start with "Preview". The plan is to take them to full skills with validated examples.

## Where to go next

- [Commands](/commands/start): one page per command, with its modes, the questions it asks and the checks it runs.
- [Reference guides](/docs/kubernetes): the guides the skills read on demand. They also read as a plain handbook.
- [COMMANDS.md](https://github.com/nitinjain999/platform-skills/blob/main/COMMANDS.md): every command with its arguments and example prompts.
