---
name: dev-setup
description: "Preview: get a fresh clone to a working dev environment with pinned tools, a dev container and a kind cluster. Use when asked what do I need installed, works on my machine but not theirs, set up a dev container, or wrong version on PATH. Not for picking commands: use start for that."
argument-hint: "[check|tools|devcontainer|cluster|doctor] [path, version manager or error message]"
title: "Dev Setup Command"
sidebar_label: "dev-setup"
custom_edit_url: null
---

# Dev Setup Command

Preview in 2.0.0: a first draft, checked against the Dev Container specification and the mise, asdf, kind, pre-commit, GitHub Codespaces and VS Code documentation on 2026-12-12 but not yet exercised across real repositories. Report problems as issues.

Get a developer from a fresh clone to a working local environment, reproducibly: which tools and versions the repository needs, one pinned tool-version file, a dev container, a local Kubernetes cluster for testing manifests, and the failures that follow setup.

This skill makes the machine and the repository ready to work in. Which handbook commands to run after that belongs to `/platform-skills:start`.

Input: `$ARGUMENTS`

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Modes

| Mode | What it does | Writes | Runs |
|---|---|---|---|
| `check` | Works out which tools and versions the repository needs and compares them with the PATH | Nothing | Version commands only |
| `tools` | Pins those versions in one file, for mise (default) or asdf | `mise.toml` or `.tool-versions`, after showing it | Read-only listing |
| `devcontainer` | Writes a dev container for VS Code and GitHub Codespaces | `.devcontainer/devcontainer.json`, after showing it | A JSON parse |
| `cluster` | Local Kubernetes cluster with kind for testing manifests | `kind-config.yaml`, after showing it | `kind create cluster` and `kind delete cluster`, each after a yes |
| `doctor` | Diagnoses what breaks after setup | Nothing | Read-only checks |

## Interactive Wizard (fires when no mode is provided)

**Q1: Mode?**
```
What do you need?
  1. check         which tools and versions this repository needs, and what is missing on this machine
  2. tools         pin the versions in mise.toml (or .tool-versions for asdf)
  3. devcontainer  a .devcontainer/devcontainer.json for VS Code and GitHub Codespaces
  4. cluster       a local kind cluster for testing manifests
  5. doctor        wrong version on PATH, shims not active, Docker not running, port in use, proxy, pre-commit, Apple Silicon

Enter 1-5 or mode name:
```

**Q2: Context** (one question, after the mode is known; `check` needs none):
- **tools**: `mise (default) or asdf?` Ask only when the repository tracks neither `mise.toml` nor `.tool-versions`.
- **devcontainer**: `Which ports does the application listen on?` Ask only when no tracked file answers it.
- **cluster**: `Which Kubernetes minor version do the manifests target?`
- **doctor**: `Paste the exact error and the command that produced it.`

## Rules for every mode

- Read `references/dev-setup.md` before responding.
- **Never install.** This skill does not install, download or upgrade a tool, and does not run a package manager or a version manager's install or sync command (`mise install`, `mise use`, `asdf install`, `asdf plugin add`, `pre-commit install`, or any language package manager). It prints the command and the tool's install page; the developer runs it in their own terminal.
- **Read tracked files only.** Inventory with `git ls-files`. Do not open `.env*`, `*.tfvars` or key files: they say nothing about tools. In a folder that is not a git repository, list files with your file tools, skip `.git/`, `node_modules/`, `vendor/` and `.terraform/`, and say that untracked files are included.
- **Check the PATH with version commands only**: `command -v <tool>`, then the tool's version command from the table in `check`.
- **Show, then write.** Print the whole file and its path, and write it only after a yes. If the file exists, show the difference and never overwrite silently. This skill does not commit.
- **Containers and clusters need a yes.** Creating or deleting a kind cluster is shown with its blast radius and run only after a yes. One yes covers one command. Opening a dev container or a codespace is done by the developer in their editor or on GitHub.
- A local secret the developer needs goes through `/platform-skills:secrets`, never into `devcontainer.json`, `mise.toml` or a command line.

## Mode: check

Read-only. Answers "what do I need installed for this repository".

1. Inventory the tracked files that declare a tool or a version:

   ```bash
   git ls-files -- '*mise.toml' '*.tool-versions' '*.nvmrc' '*.node-version' '*.python-version' \
     '*.terraform-version' '*go.mod' '*package.json' '*.tf' '*Dockerfile*' '.github/workflows/*' \
     '*Chart.yaml' '*.pre-commit-config.yaml' '.devcontainer/*' '.devcontainer.json'
   ```

2. Read each hit and take the version from the field that carries it: `[tools]` in `mise.toml`, one line per tool in `.tool-versions`, the content of `.nvmrc`, `.python-version` and `.terraform-version`, the `go` and `toolchain` directives in `go.mod`, `engines` in `package.json`, `required_version` in a `terraform` block, the `FROM` line of a `Dockerfile`, the `with:` inputs of setup actions in workflows, `minimum_pre_commit_version` in `.pre-commit-config.yaml`. A `Chart.yaml` means `helm` is needed; a `Dockerfile` or `.devcontainer/` means a container engine is. The full table, and which values are exact pins and which are ranges, is in `references/dev-setup.md` → Where a repository declares its tools. Two files that disagree are a finding, not something to settle silently: report the tool as `conflict` and name both files.
3. For each tool, run `command -v <tool>` and, when it prints a path, the version command:

   | Tool | Version command | Install page |
   |---|---|---|
   | mise | `mise --version` | <https://mise.jdx.dev/installing-mise.html> |
   | asdf | `asdf version` | <https://asdf-vm.com/guide/getting-started.html> |
   | Node.js | `node --version` | <https://nodejs.org/en/download> |
   | Go | `go version` | <https://go.dev/doc/install> |
   | Python | `python3 --version` | <https://www.python.org/downloads/> |
   | Terraform | `terraform version` | <https://developer.hashicorp.com/terraform/install> |
   | kubectl | `kubectl version --client` | <https://kubernetes.io/docs/tasks/tools/> |
   | Helm | `helm version --short` | <https://helm.sh/docs/intro/install/> |
   | Docker | `docker --version`, then `docker info` for the engine | <https://docs.docker.com/engine/install/> |
   | kind | `kind version` | <https://kind.sigs.k8s.io/docs/user/quick-start/#installation> |
   | pre-commit | `pre-commit --version` | <https://pre-commit.com/#install> |

   A tool not in this table: read its version flag from its own documentation, or report `found: not checked`. Do not guess a flag.

4. Print the table. Status is one of `ok`, `wrong version`, `missing`, `conflict`, `not pinned`.

   ```
   Tool        Needed                              Found     Status          Install page
   node        24.11.1 (.nvmrc)                    26.15.0   wrong version   https://nodejs.org/en/download
   terraform   >= 1.9 (infra/versions.tf)          1.17.3    ok
   helm        not pinned (charts/api/Chart.yaml)  none      missing         https://helm.sh/docs/intro/install/
   pre-commit  >= 4.0.0 (.pre-commit-config.yaml)  4.7.0     ok
   docker      not pinned (Dockerfile)             29.1.3    ok              engine answers docker info

   2 of 5 need attention. Nothing was installed or changed.
   ```

→ **Next:** `/platform-skills:dev-setup tools` to pin what is `not pinned` or in `conflict`; `/platform-skills:dev-setup doctor` when a tool is installed at the right version but another one answers.

## Mode: tools

Write one pinned tool-version file from what `check` found: `mise.toml` by default, `.tool-versions` when the developer asks for asdf or the repository already tracks one.

1. Run `check` first if it has not run. Use exact versions: in mise, `"24"` is a prefix, so two machines can resolve it differently. Where the repository gives only a range (`>= 1.9`), propose the version installed on this machine if it satisfies the range, and ask. Never invent a version.
2. Show the file, then write it after a yes.

   ```toml
   # mise.toml
   [tools]
   node = "24.11.1"
   terraform = "1.17.3"
   kubectl = "1.37.4"
   helm = "4.3.3"
   kind = "0.33.0"
   pre-commit = "4.7.0"
   ```

   Keep it to `[tools]`. A `mise.toml` with `[env]`, hooks, templates or settings can run code, so mise loads it only once it is trusted; this skill does not write those sections. The asdf form, with asdf's plugin names (`nodejs`, not `node`), is in the reference.
3. Verify, read-only: `mise ls --current` lists the versions the loaded config files request and `mise ls --missing` those not yet installed. Then print for the developer to run, and do not run it:

   ```
   mise install          # installs every version mise.toml requests that is not installed yet
   ```

   mise itself: <https://mise.jdx.dev/installing-mise.html>. For asdf: `asdf plugin add <name>` once per tool, then `asdf install`.

**Blast radius:** one tracked file. Once committed, it changes which version every teammate's mise or asdf selects in this directory. `mise.toml` wins over `.tool-versions` when both declare a tool, so do not keep two files that pin the same tool. **Rollback:** delete the file; nothing else changed.

→ **Next:** `/platform-skills:renovate` to keep the pins current; `/platform-skills:github-actions` or `/platform-skills:gitlab-ci` so CI uses the same versions.

## Mode: devcontainer

Write `.devcontainer/devcontainer.json`: a base image pinned by digest, Dev Container Features with a Feature version and a tool version each, forwarded ports, a post-create command that only uses what the image already has, and editor extensions.

1. Take tools and versions from `check`, ports from tracked files (`EXPOSE` in a `Dockerfile`, a Compose file, the README) or from the developer.
2. Show the file, then write it after a yes.

   ```json
   {
     "name": "payments-api",
     "image": "mcr.microsoft.com/devcontainers/base:ubuntu-24.04@sha256:d94c97dd9cacf183d0a6fd12a8e87b526e9e928307674ae9c94139139c0c6eae",
     "features": {
       "ghcr.io/devcontainers/features/node:2.1.2": { "version": "24.11.1", "pnpmVersion": "none" },
       "ghcr.io/devcontainers/features/terraform:1.5.1": { "version": "1.17.3", "tflint": "none", "terragrunt": "none" }
     },
     "forwardPorts": [8080],
     "portsAttributes": { "8080": { "label": "payments-api", "onAutoForward": "notify" } },
     "postCreateCommand": "node --version && terraform version",
     "customizations": {
       "vscode": { "extensions": ["dbaeumer.vscode-eslint", "HashiCorp.terraform"] }
     }
   }
   ```

   The digest and Feature versions are the ones published on 2026-12-12; read the current ones before writing (the reference says how). Set the version option of every tool the project uses: one left at its default `latest` is not pinned. A Feature can have further options that default to `latest` for its own helpers (the node Feature's `nvmVersion` is one); set those too when the image has to rebuild identically. The post-create command prints versions and downloads nothing. Validate with `jq empty .devcontainer/devcontainer.json`. That check holds only for a file written without comments, as this one is: `devcontainer.json` may carry comments, which `jq` rejects, so a parse error on an existing file with comments is not a broken file.
3. Say how to open it:
   - **VS Code:** with the Dev Containers extension (`ms-vscode-remote.remote-containers`) and a running container engine, run **Dev Containers: Reopen in Container** from the Command Palette (F1). After editing the file, **Dev Containers: Rebuild Container**.
   - **GitHub Codespaces:** after the file is pushed, on the repository page click **Code**, then the **Codespaces** tab, and create a codespace. Codespaces reads `.devcontainer/devcontainer.json` or `.devcontainer.json`.

**Blast radius:** nothing runs until someone opens it. Opening builds an image and starts a container on that machine: the dev container tool, not this skill, pulls the base image and each Feature. A codespace is billed compute. This skill does not write `privileged`, `capAdd`, `securityOpt`, a Docker socket mount or the `docker-in-docker` Feature unless asked, and then states the risk. **Rollback:** delete `.devcontainer/` and remove the container in the editor or with the container engine.

→ **Next:** a custom image instead of Features goes through `/platform-skills:dockerfile`; pins are kept current by `/platform-skills:renovate`.

## Mode: cluster

A local Kubernetes cluster with kind, for testing manifests before they reach a shared cluster.

1. Read-only checks: `kind version` (node image digests belong to one kind release), `docker info` (the engine must be running), `kind get clusters` (is the name taken).
2. Show the config, then write it after a yes. The digest below is the one the kind v0.33.0 release notes list for Kubernetes v1.37.0; for another kind version or Kubernetes minor, take the image from that release's notes at <https://github.com/kubernetes-sigs/kind/releases>.

   ```yaml
   # kind-config.yaml
   kind: Cluster
   apiVersion: kind.x-k8s.io/v1alpha4
   name: payments-dev
   nodes:
     - role: control-plane
       image: kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5
   ```

3. Show the commands with what they cost, and run each only after its own yes.

   ```bash
   kind create cluster --config kind-config.yaml --wait 5m
   kubectl cluster-info --context kind-payments-dev
   kind delete cluster --name payments-dev
   ```

**Blast radius:** `kind create cluster` pulls the node image, starts one container per node, adds the context `kind-payments-dev` to the kubeconfig and makes it the current context. Pass `--context kind-payments-dev` to every `kubectl` command so a manifest never lands on another cluster. **Memory:** kind's documentation gives no figure for a running cluster. It asks for at least 6 GB, with 8 GB recommended, for the Docker Desktop VM when building Kubernetes, and says multi-node clusters need more. Measure with `docker stats --no-stream`. **Verify:** `kind get clusters` and `kubectl get nodes --context kind-payments-dev`. **Rollback:** `kind delete cluster --name payments-dev` removes the node containers and the kubeconfig entry; if that context was current, none is current afterwards.

→ **Next:** `/platform-skills:kubernetes` for the manifests themselves.

## Mode: doctor

Answer in the handbook's shape: **Problem, Evidence to collect, Common causes, Fix, Prevention, Rollback.** Collect evidence before proposing a fix. Every check below is read-only; every fix is a command or an edit the developer makes. Never propose bypassing a failing hook. Runbooks: `references/dev-setup.md` → Troubleshooting. Anything outside these seven: `/platform-skills:debug`.

| Symptom | First evidence | Usual cause |
|---|---|---|
| The wrong tool version answers | `type -a node`, `mise which node`, `mise ls --current` (asdf: `asdf current`, `asdf which node`) | Another install sits earlier on the PATH, or the version manager is not active in this shell |
| `command not found` right after `mise install` or `asdf install` | `mise doctor` (exits 1 on a problem); for asdf, is the shims directory on the PATH | Shell activation or the shims directory is missing from the shell startup file; an editor never reads that file |
| `Cannot connect to the Docker daemon` | `docker info`, and whether `DOCKER_HOST` is set | The engine is not running, or the client points at another host |
| A port is already in use | `ss -ltnp` on Linux; `docker ps` for a container that publishes it | An earlier run, another project's container, or a second kind cluster holds the port |
| Dev container build fails behind a proxy | The failing build step and the proxy settings of the Docker client and daemon | The build or a Feature cannot reach its download host; the daemon, the client and the build each take proxy settings separately |
| A pre-commit hook fails on the first run | `pre-commit --version`, `pre-commit validate-config`, and the hook output the developer pastes | A hook changed files (stage them and commit again), a hook environment could not be built, or `minimum_pre_commit_version` is higher than what is installed |
| An image fails, or runs much slower, on Apple Silicon | `uname -m`, `docker buildx imagetools inspect <image>` | The image has no `linux/arm64` variant and runs under emulation. kind node images must match the host platform |

## Reference

Full guidance: `references/dev-setup.md`

- Which handbook commands to run next: `/platform-skills:start`
- Dockerfile quality: `/platform-skills:dockerfile`
- Keeping pinned versions current: `/platform-skills:renovate`
- CI that mirrors the local setup: `/platform-skills:github-actions` or `/platform-skills:gitlab-ci`
- Secrets a developer needs locally: `/platform-skills:secrets`
- AI agent configuration: `/platform-skills:setup-agents`
- Not covered in this draft: Docker Compose dev containers, Podman and nerdctl, Windows without WSL 2, Nix, language package installs, minikube and k3d.
