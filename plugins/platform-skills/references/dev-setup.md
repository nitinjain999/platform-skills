---
title: Dev Setup
custom_edit_url: null
---

# Dev Setup Reference

Preview in 2.0.0: a first draft, checked against the Dev Container specification and the mise, asdf, kind, pre-commit, GitHub Codespaces and VS Code documentation on 2026-12-12 but not yet exercised across real repositories. Report problems as issues.

From a fresh clone to a working local environment, reproducibly: tool versions, a dev container, a local cluster and the failures that follow setup. The interactive workflow is `/platform-skills:dev-setup`.

## Contents

- Scope and conventions
- Where a repository declares its tools
- Checking what is installed
- Pinning tools with mise
- Pinning tools with asdf
- Dev container
- Local cluster with kind
- Git hooks with pre-commit
- Troubleshooting
- Not covered in this draft
- Versions checked
- Further reading

## Scope and conventions

**Problem:** a repository builds on one laptop and fails on the next, because each developer installed whatever version was current that day. **Fix:** declare every tool and version in tracked files, and let a version manager or a dev container supply them. **Prevention:** keep the pins current with `/platform-skills:renovate` and make CI read the same files (`/platform-skills:github-actions`, `/platform-skills:gitlab-ci`).

- The workflow never installs, downloads or upgrades a tool, and never runs a package manager or a version manager's install or sync command. Commands marked **developer runs** are printed for the developer's own terminal. Only **read-only** commands run without asking.
- Files are shown in full before they are written, and nothing is committed. A kind cluster is created or deleted only after a yes.
- `payments-api`, `payments-dev`, port `8080` and the version numbers are example values.
- No secret goes into `devcontainer.json`, `mise.toml`, a kind config or a command line. Local secrets are the job of `/platform-skills:secrets`.

[//]: # (full-plugin-only)

- `YOUR_PROXY_HOST`, `OWNER/REPO` and `BRANCH` are placeholders: ask for the real values.
- A proxy URL that carries a user name and password is a secret too.

[//]: # (/full-plugin-only)

## Where a repository declares its tools

Read tracked files only (`git ls-files`). The field decides whether the value is an exact pin, a range or only a hint.

| Tracked file | Tool | Field | What the value is |
|---|---|---|---|
| `mise.toml`, `.mise.toml` | Each key under `[tools]` | `node = "24.11.1"` | Exact when the full version is written; `"24"` is a prefix |
| `.tool-versions` | One tool per line | `nodejs 24.11.1` | Exact. asdf expects exact versions |
| `.nvmrc`, `.node-version` | Node.js | The file's content | A version or an alias |
| `.python-version` | Python | The file's content | A version |
| `.terraform-version` | Terraform | The file's content | The version tfenv installs and selects |
| `*.tf` | Terraform CLI | `required_version` in the `terraform` block | A constraint. It covers the CLI only, not providers |
| `go.mod` | Go | `go` directive, `toolchain` directive | `go` is the minimum version, mandatory since Go 1.21. `toolchain` is a suggested toolchain, never lower than `go` |
| `package.json` | Node.js | `engines.node` | A range such as `>=24 <25` |
| `Dockerfile` | Container engine; the runtime inside the image | `FROM` | The image tag or digest the build uses |
| `.github/workflows/*.yml` | Whatever CI sets up | `with:` inputs of setup actions, for example `node-version` or `node-version-file` on `actions/setup-node` | What CI really runs. When both inputs are set, `node-version` wins |
| `Chart.yaml` | Helm | Presence of the file | `helm` is needed; the file pins no CLI version |
| `.pre-commit-config.yaml` | pre-commit | `minimum_pre_commit_version` (default `'0'`), `default_language_version` | A minimum, and the language versions hooks run with |
| `.devcontainer/devcontainer.json`, `.devcontainer.json` | Container engine, an editor that supports dev containers | `image`, `features` | The image and Feature versions the container is built from |

Reconcile in this order:

1. An exact pin outranks a range. A pin outside a range in another file is a `conflict`: name both files and both values.
2. A version in a workflow that differs from the local pin is the usual cause of "passes locally, fails in CI". Report it as a `conflict` too.
3. Tools with no version anywhere are `not pinned`. `/platform-skills:dev-setup tools` pins them.

mise reads `.nvmrc` and `.python-version` only for tools listed in its `idiomatic_version_file_enable_tools` setting, which is empty by default. A `.nvmrc` alone therefore does not make mise select that Node.js version: put the version in `mise.toml`.

## Checking what is installed

`command -v node` prints the path that answers, or nothing. `type -a node` lists every `node` on the PATH in order, which shows who wins. Then run the tool's version command. All of these are **read-only**.

| Tool | Version command | Output observed on 2026-12-12 | Install page |
|---|---|---|---|
| mise | `mise --version` | `2026.12.6 linux-x64 (2026-12-09)` | <https://mise.jdx.dev/installing-mise.html> |
| asdf | `asdf version` | not observed | <https://asdf-vm.com/guide/getting-started.html> |
| Node.js | `node --version` | `v26.15.0` | <https://nodejs.org/en/download> |
| Go | `go version` | not observed | <https://go.dev/doc/install> |
| Python | `python3 --version` | `Python 3.14.4` | <https://www.python.org/downloads/> |
| Terraform | `terraform version` | `Terraform v1.17.3` | <https://developer.hashicorp.com/terraform/install> |
| kubectl | `kubectl version --client` | `Client Version: v1.37.4` | <https://kubernetes.io/docs/tasks/tools/> |
| Helm | `helm version --short` | `v4.3.3+gcd79a89` | <https://helm.sh/docs/intro/install/> |
| Docker | `docker --version`; `docker info` asks the engine | `Docker version 29.1.3, build ...` | <https://docs.docker.com/engine/install/> |
| kind | `kind version` | `kind v0.33.0 go1.26.7 linux/amd64` | <https://kind.sigs.k8s.io/docs/user/quick-start/#installation> |
| pre-commit | `pre-commit --version` | `pre-commit 4.7.0` | <https://pre-commit.com/#install> |

When a tool is missing, stop and link its install page: it lists the supported methods for each operating system.

## Pinning tools with mise

`mise.toml` in the repository root declares the tools under `[tools]`. Write that section only, and commit the file; teammates and CI then get the same versions.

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

The tool names are the ones the mise registry lists in 2026.12.6: `node`, `go`, `python`, `terraform`, `kubectl`, `helm`, `kind`, `pre-commit`.

| Fact | Consequence |
|---|---|
| `"24"` is a prefix, not an exact version | Two machines can resolve it differently. Write the full version |
| mise also reads `.tool-versions`; when both files declare a tool, `mise.toml` wins | One file per repository, or the second one drifts unnoticed |

[//]: # (full-plugin-only)

| Fact | Consequence |
|---|---|
| A `mise.toml` with `[env]`, hooks, templates or settings can run code, so mise loads it only once it is trusted | Write `[tools]` only. For a file from someone else, read it before running `mise trust` |

[//]: # (/full-plugin-only)

| Command | Who runs it | What it does |
|---|---|---|
| `mise ls --current` | read-only | Versions the loaded config files request, and the file each comes from |
| `mise ls --missing` | read-only | Requested versions that are not installed |
| `mise which node` | read-only | The real path mise would run for `node` here, bypassing shims |
| `mise doctor` | read-only | Version, activation and shims, config files, tools, then problems with a suggested fix. Exits 1 on a problem |
| `mise install` | developer runs | Installs every requested version that is not installed yet |
| `mise use --pin node@24` | developer runs | Installs if needed and writes the resolved exact version into `mise.toml` |

**Shell activation (developer adds one line, once).** mise must be on the PATH before the line runs. The line loads the output of `mise activate <shell>` into the shell at startup; copy the exact line for the shell from the examples in [`mise activate`](https://mise.jdx.dev/cli/activate.html).

| Shell | Startup file | The line loads the output of |
|---|---|---|
| Bash | `~/.bashrc` | `mise activate bash` |
| Zsh | `~/.zshrc` | `mise activate zsh` |
| Fish | `~/.config/fish/config.fish` | `mise activate fish` |

Activation updates the PATH as the shell changes directories. Editors, IDEs and other programs that do not start from that shell need shims instead: the same line built on `mise activate bash --shims`, in a login profile, puts `~/.local/share/mise/shims` on the PATH. Shims cover the tools but do not set `[env]` variables in the shell, and `which` prints the shim. Scripts and CI can call `mise exec -- <command>` with no activation at all.

**Blast radius** of committing `mise.toml`: every teammate with mise active gets these versions in this directory on their next `mise install`. **Verify:** `mise ls --current`. **Rollback:** delete the file.

## Pinning tools with asdf

```text
# .tool-versions
nodejs 24.11.1
terraform 1.17.3
kubectl 1.37.4
helm 4.3.3
kind 0.33.0
pre-commit 4.7.0
```

One tool per line, the plugin name then an exact version; `#` starts a comment. The file applies to its directory and every subdirectory. asdf names differ from mise names for some tools:

| Tool | asdf plugin | mise name |
|---|---|---|
| Node.js | `nodejs` | `node` |
| Go | `golang` | `go` |
| Python, Terraform, kubectl, Helm, kind, pre-commit | `python`, `terraform`, `kubectl`, `helm`, `kind`, `pre-commit` | the same |

| Command | Who runs it | What it does |
|---|---|---|
| `asdf version` | read-only | The installed asdf version |
| `asdf current` | read-only | The version set or in use for each tool |
| `asdf which node` | read-only | The path to the executable asdf would run |
| `asdf plugin add nodejs` | developer runs | Adds the plugin; needed once per tool before installing |
| `asdf install` | developer runs | Installs every version listed in `.tool-versions` |
| `asdf reshim nodejs 24.11.1` | developer runs | Recreates the shims for that version |

asdf works through one PATH entry, added by the developer to `~/.bashrc` or `~/.zshrc`: `export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"`.

For a team split between asdf and mise that shares one `.tool-versions`, see mise's [Migrating from asdf](https://mise.jdx.dev/dev-tools/comparison-to-asdf.html).

## Dev container

A `devcontainer.json` describes the container an editor builds and connects to. VS Code (Dev Containers extension) and GitHub Codespaces both read it, from `.devcontainer/devcontainer.json` or `.devcontainer.json` in the repository root. Alternatives to choose from go in `.devcontainer/<folder>/devcontainer.json`, one level deep only.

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

Validate with `jq empty .devcontainer/devcontainer.json`. That check holds only for a file written without comments, as this one is: `devcontainer.json` may carry comments, which `jq` rejects, so a parse error on an existing file with comments is not a broken file.

| Property | Meaning | Note |
|---|---|---|
| `image` | The image the container is created from | Pin by digest. `build.dockerfile` (a path relative to `devcontainer.json`) replaces it when the repository has its own Dockerfile: `/platform-skills:dockerfile` |
| `features` | Feature IDs and their options | `:latest` is implied when the tag is left out. Append the version to pin |
| `forwardPorts` | Ports always forwarded from the container to the local machine | Numbers, or `"host:port"` values such as `"db:5432"` |
| `portsAttributes` | Options per port: `label`, `onAutoForward`, `requireLocalPort` | `onAutoForward` is `notify` (default), `openBrowser`, `openBrowserOnce`, `openPreview`, `silent` or `ignore` |
| `postCreateCommand` | Runs inside the container, last of the three create-time commands | A string goes through a shell; an array does not |
| `customizations.vscode.extensions` | Extension IDs installed inside the container | Read by VS Code and by Codespaces |
| `hostRequirements` | Minimum `cpus`, `memory`, `storage` | For example `"hostRequirements": { "memory": "4gb" }` |

### Pinning the image and the Features

```bash
# read-only: asks the registry, pulls nothing
docker buildx imagetools inspect mcr.microsoft.com/devcontainers/base:ubuntu-24.04
```

The `Digest:` line is the value to put after `@`. The same output lists the platforms; this image carried `linux/amd64` and `linux/arm64` on 2026-12-12. The [Features index](https://containers.dev/features) shows each Feature's reference and latest version.

| Feature (version on 2026-12-12) | Version options to set | Extension it adds |
|---|---|---|
| `ghcr.io/devcontainers/features/node:2.1.2` | `version` (default `lts`), `pnpmVersion` (default `latest`; `none` skips it), `nvmVersion` (default `latest`) | `dbaeumer.vscode-eslint` |
| `ghcr.io/devcontainers/features/go:1.4.1` | `version` (default `latest`), `golangciLintVersion` (default `latest`) | `golang.Go` |
| `ghcr.io/devcontainers/features/python:1.8.2` | `version` (default `os-provided`); `installTools` (default `true`) adds unpinned tools | `ms-python.python`, `ms-python.vscode-pylance`, `ms-python.autopep8` |
| `ghcr.io/devcontainers/features/terraform:1.5.1` | `version`, `tflint`, `terragrunt` (each default `latest`; `none` skips tflint or terragrunt) | `HashiCorp.terraform` |
| `ghcr.io/devcontainers/features/kubectl-helm-minikube:1.3.2` | `version` for kubectl, `helm`, `minikube` (each default `latest`; `none` skips one) | none |

An option left at `latest` installs a different version next month. Set each one, or the container is not reproducible.

### What not to write by default

```json
{ "privileged": true, "features": { "ghcr.io/devcontainers/features/docker-in-docker:4.1.4": {} } }
```

❌ The specification says `privileged` is required for Docker-in-Docker and "has security implications particularly when running directly on Linux". ✅ Leave `privileged`, `capAdd`, `securityOpt` and Docker socket mounts out unless the developer asks, and state the risk when they do. `initializeCommand` runs on the **host machine**, not in the container: do not write it. A post-create command that fetches packages is the developer's decision, not part of a generated file.

### Opening it

- **VS Code.** Needs a running container engine and the Dev Containers extension (`ms-vscode-remote.remote-containers`). Run **Dev Containers: Reopen in Container** from the Command Palette (F1). After changing the file, run **Dev Containers: Rebuild Container**.
- **GitHub Codespaces.** Push the file. On the repository page click **Code**, then the **Codespaces** tab, and create the codespace; **New with options** lets you choose among several configurations. In an open codespace, **Rebuild now** applies a changed file. The image must be allowed by any organization image policy.

[//]: # (full-plugin-only)

From a terminal, the developer can create the codespace with `gh codespace create -r OWNER/REPO -b BRANCH --devcontainer-path .devcontainer/devcontainer.json`.

[//]: # (/full-plugin-only)

**Blast radius:** the file does nothing until opened. Opening pulls the base image and each Feature and starts a container; a codespace is billed compute. **Rollback:** delete `.devcontainer/`, then remove the container and image with the container engine, or delete the codespace.

## Local cluster with kind

kind runs each Kubernetes node as a container. Use it to test manifests, charts and policies before they reach a shared cluster.

```yaml
# kind-config.yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: payments-dev
nodes:
  - role: control-plane
    image: kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5
    extraPortMappings:
      - containerPort: 30080   # a NodePort Service on 30080 answers on localhost:8080
        hostPort: 8080
```

Add `- role: worker` entries, each with the same `image`, for a multi-node cluster.

Node images are built per kind release, and the release notes say the `@sha256` digest must be used to get an image built for that release. For kind v0.33.0:

| Kubernetes | Image |
|---|---|
| v1.37.0 (default) | `kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5` |
| v1.36.4 | `kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed` |
| v1.35.8 | `kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0` |
| v1.34.11 | `kindest/node:v1.34.11@sha256:44e222ee2132dab25ff87301682f89eb82c7880ea3a1bf543bfe9708fd08d67d` |

Pick the minor version the manifests target. For another kind version, read its notes at <https://github.com/kubernetes-sigs/kind/releases>. These images support amd64 and arm64, and the platform must match the host.

```bash
# read-only
kind version
docker info
kind get clusters

# after a yes: creates the cluster and waits up to five minutes for the control plane
kind create cluster --config kind-config.yaml --wait 5m

# read-only
kubectl cluster-info --context kind-payments-dev
kubectl get nodes --context kind-payments-dev

# after a yes: removes it
kind delete cluster --name payments-dev
```

| Flag | Meaning |
|---|---|
| `--config` | Path to the kind config file |
| `--name` | Cluster name. Overrides the `name` in the config; the default is `kind` |
| `--wait` | How long to wait for the control plane to be ready. Needs a unit: `30s`, `5m` |
| `--kubeconfig` | Write to this kubeconfig instead of the default one |

**Blast radius:** creation pulls the node image, starts one container per node, adds the context `kind-payments-dev` to the kubeconfig and sets it as the current context. From then on a bare `kubectl apply` goes to whichever context is current, so pass `--context kind-payments-dev` every time.

**Memory:** kind's documentation gives no figure for a running cluster. For Docker Desktop on macOS and Windows it asks for at least 6 GB of RAM for the virtual machine, 8 GB recommended, when building Kubernetes, and notes that multi-node clusters and additional components need more. Measure the real cost with `docker stats --no-stream` once the cluster is up.

**Rollback:** `kind delete cluster --name payments-dev` removes the node containers and the kubeconfig entry. If that context was the current one, no context is current afterwards: select one with `kubectl config use-context`. Confirm with `kind get clusters` and `kubectl config get-contexts`.

A locally built image is not visible to the cluster until the developer loads it: `kind load docker-image payments-api:dev --name payments-dev`. Without `--name` it goes to the cluster called `kind`, and the Pod fails to pull.

On Docker Desktop for macOS and Windows the node containers are not reachable by IP from the host; `extraPortMappings` is one documented workaround.

## Git hooks with pre-commit

| Command | Who runs it | What it does |
|---|---|---|
| `pre-commit --version` | read-only | The installed version |
| `pre-commit validate-config` | read-only | Validates `.pre-commit-config.yaml` |
| `pre-commit install` | developer runs | Writes the hook script to `.git/hooks/pre-commit` |
| `pre-commit install --install-hooks` | developer runs | Also builds every hook's environment now instead of at the first commit |
| `pre-commit run --all-files` | developer runs | Runs every hook against every file; the first run builds the hook environments |

Each hook runs in its own environment, created the first time the hook is called. That first run fetches the hook repositories, so these commands stay with the developer.

## Troubleshooting

Every command under "Evidence to collect" is read-only. Every fix is something the developer runs or edits.

### Problem 1: the wrong tool version answers

**Symptoms:** `node --version` prints `v26.15.0` in a repository whose `mise.toml` pins `24.11.1`.

**Evidence to collect:**

```bash
type -a node            # every node on the PATH, in order
mise which node         # the path mise would run here
mise ls --current       # what the config files request
mise doctor             # activation and shims status
```

For asdf: `asdf current` and `asdf which node`.

| Evidence | Cause |
|---|---|
| The first `type -a` line is outside the version manager's directories | Another install is earlier on the PATH |
| `mise which node` shows the pinned version but the shell runs another | mise is not activated in this shell |
| `mise ls --current` marks the version `(missing)` | The pin is not installed yet |

**Fix:** add the activation line to the shell startup file (Pinning tools with mise) and open a new shell; for a missing version the developer runs `mise install`. **Validation:** `node --version` prints the pin. **Prevention:** one pin file per repository. **Rollback:** remove the activation line.

### Problem 2: command not found after the version manager installed the tool

**Symptoms:** `mise install` or `asdf install` succeeded, and the shell or the editor still cannot find the tool.

**Evidence to collect:** `mise doctor` (it reports whether shell activation and shims are set up and exits 1 on a problem); `echo "$PATH"` to see whether the shims directory is there.

**Common causes:** the activation line is not in the startup file of the shell in use; the editor did not start from that shell and never ran the startup file; for asdf, the shims PATH line is missing or the shims were not recreated after a new executable arrived.

**Fix:** add the activation line; for editors add `mise activate --shims` to a login profile; for asdf add the PATH line, and run `asdf reshim <name> <version>`. **Validation:** a new shell finds the tool; `mise doctor` exits 0. **Prevention:** put the one-line setup in the repository's README. **Rollback:** remove the line.

### Problem 3: the container engine is not running

**Symptoms:** `Cannot connect to the Docker daemon`; `kind create cluster` or a dev container build fails at once.

**Evidence to collect:** `docker info` is the way to ask Docker whether it is running, on any operating system. On Linux, `systemctl is-active docker` (it needs no root). Check whether `DOCKER_HOST` is set: the client may be pointing at another host.

**Common causes:** Docker Desktop is not started; the daemon is stopped; `DOCKER_HOST` points at an unreachable host; on Linux the user has no permission to use Docker (kind's known issues link Docker's page on managing Docker as a non-root user).

**Fix:** the developer starts Docker Desktop or the daemon, or unsets `DOCKER_HOST`. **Validation:** `docker info` returns without an error. **Prevention:** `check` runs `docker info`, not only `docker --version`. **Rollback:** none needed.

### Problem 4: a port is already in use

**Symptoms:** a forwarded port lands on a different local port, or a container does not start and Docker reports `Bind for 0.0.0.0:8080 failed: port is already allocated` or `bind: address is already in use`.

**Evidence to collect:** `ss -ltnp` on Linux lists listening TCP sockets with the owning process; `docker ps` shows which containers publish which ports; `kind get clusters` shows an older cluster that may still hold the port.

**Fix:** stop the process or container that holds the port, or change the port. In `devcontainer.json`, `"requireLocalPort": true` under `portsAttributes` makes the tool tell you when the same local port is unavailable; with `false` it silently maps to another one. For kind, change `hostPort` in the config, then delete and create the cluster again (both after a yes). **Validation:** the application answers on the expected port. **Prevention:** give each project its own ports and write them in the README. **Rollback:** restore the previous port value.

### Problem 5: the dev container build fails behind a proxy

**Symptoms:** the image pull, a Feature install or a package step times out or cannot resolve a host.

**Evidence to collect:** the failing step in the build log tells which of three parties lacks the proxy: the daemon (pulling images), the client and build (steps inside the build), or a Feature's own download.

**Fix:** the developer sets the proxy on their own machine; it is machine configuration, not a repository file, and the daemon, the client and builds, a Feature, and kind's nodes each take it separately. Docker's [Daemon proxy configuration](https://docs.docker.com/engine/daemon/proxy/) and [Use a proxy server with the Docker CLI](https://docs.docker.com/engine/cli/proxy/) pages show where. **Validation:** the build passes the step that failed. **Prevention:** document the proxy host, and the hosts that bypass it, in the team's onboarding page. **Rollback:** undo the machine setting that was changed.

[//]: # (full-plugin-only)

Where each one is set:

| Where | Setting | Source |
|---|---|---|
| Docker daemon | `proxies` in `daemon.json`, then restart the daemon. Docker Desktop ignores `daemon.json`: use its settings | [Daemon proxy configuration](https://docs.docker.com/engine/daemon/proxy/) |
| Docker client and builds | `proxies.default` with `httpProxy`, `httpsProxy`, `noProxy` in the Docker client configuration file. It sets the proxy environment variables and build arguments | [Use a proxy server with the Docker CLI](https://docs.docker.com/engine/cli/proxy/) |
| A Feature | The `python` and `terraform` Features have an `httpProxy` option | The Feature's page in the [index](https://containers.dev/features) |
| kind nodes | `HTTP_PROXY`, `HTTPS_PROXY`, `NO_PROXY` in the environment of `kind create cluster` are passed into the nodes | kind quick start |

```json
{
  "proxies": {
    "http-proxy": "http://YOUR_PROXY_HOST:3128",
    "https-proxy": "http://YOUR_PROXY_HOST:3128",
    "no-proxy": "localhost,127.0.0.0/8"
  }
}
```

Never commit a proxy URL that contains a user name or password. To roll back the daemon setting, remove the `proxies` block and restart the daemon.

[//]: # (/full-plugin-only)

### Problem 6: a pre-commit hook fails on the first run

**Symptoms:** the first `git commit` after setup is rejected.

**Evidence to collect:** `pre-commit --version`; `pre-commit validate-config`; the hook output, which names the hook id and exit code.

| Evidence | Cause | Fix |
|---|---|---|
| `Files were modified by this hook` | A formatting hook fixed files and failed the commit on purpose | Review the changes, stage them, commit again |
| An error while the output says `Installing environment` | The hook's environment could not be built: no network, a proxy, or a missing language runtime | Fix the network or install the runtime, then `pre-commit install --install-hooks` |
| A message about the required version | `minimum_pre_commit_version` is higher than the installed pre-commit | Upgrade pre-commit from its install page |
| No hook ran at all | The hook script was never installed in this clone | `pre-commit install` |

Do not bypass a failing hook: it is the same check CI will run. **Prevention:** run `pre-commit run --all-files` once after cloning, and run the same hooks in CI. **Rollback:** `pre-commit uninstall` removes the hook script.

### Problem 7: Apple Silicon and x86 images

**Symptoms:** on an Apple Silicon Mac an image fails to start, or runs much slower than on a colleague's x86 machine.

**Evidence to collect:** `uname -m` prints the host architecture (`arm64` or `x86_64`); `docker buildx imagetools inspect <image>` lists the platforms the image was published for.

**Common causes:** the image has no `linux/arm64` variant. Containers share the host kernel, so a `linux/amd64` container cannot run on an arm64 host without emulation. kind node images exist for amd64 and arm64 and must match the host.

**Fix:** choose a base image published for both platforms, and build the team's own images for both: `/platform-skills:dockerfile`. As a stopgap, `"runArgs": ["--platform=linux/amd64"]` in `devcontainer.json` asks the engine for the amd64 variant, which then runs under emulation. **Validation:** `imagetools inspect` lists `linux/arm64`, and the container starts. **Prevention:** check the platform list before pinning a digest. **Rollback:** remove the `runArgs` entry.

## Not covered in this draft

- Docker Compose dev containers (`dockerComposeFile`, `service`), prebuilt images, the `devcontainer` CLI and `.vscode/extensions.json`.
- Podman and nerdctl as the container engine, rootless kind, Windows without WSL 2.
- Nix, language package installs, and mise features other than `[tools]`, such as tasks, environments and lockfiles.
- minikube, k3d, ingress controllers and a local registry for kind.

## Versions checked

Verified against the sources below on 2026-12-12. No dev container was built and no kind cluster was started; the example `mise.toml` was parsed with `mise ls --current`.

| Source | Version |
|---|---|
| Dev Container specification, `devcontainer.json` reference and Features (`devcontainers/spec`) | `main` at commit `c95ffee` |
| Dev Container Features (`devcontainers/features`) | node 2.1.2, go 1.4.1, python 1.8.2, terraform 1.5.1, kubectl-helm-minikube 1.3.2, docker-in-docker 4.1.4 |
| `mcr.microsoft.com/devcontainers/base:ubuntu-24.04` | digest `sha256:d94c97dd...6eae`, read from the registry |
| mise | 2026.12.6, released 2026-12-09 |
| asdf | v0.20.2, released 2026-09-22 |
| kind | v0.33.0, released 2026-08-26, default node image Kubernetes v1.37.0 |
| pre-commit | 4.7.0, released 2026-10-13 |
| Docker CLI | 29.1.3 |
| GitHub Codespaces and VS Code documentation | as published on 2026-12-12 |

## Further reading

- [Dev Container metadata reference](https://containers.dev/implementors/json_reference/) and [Features](https://containers.dev/implementors/features/)
- [mise configuration](https://mise.jdx.dev/configuration.html), [shims](https://mise.jdx.dev/dev-tools/shims.html) and [`mise doctor`](https://mise.jdx.dev/cli/doctor.html)
- [asdf configuration](https://asdf-vm.com/manage/configuration.html) and [pre-commit](https://pre-commit.com/)
- [kind quick start](https://kind.sigs.k8s.io/docs/user/quick-start/), [configuration](https://kind.sigs.k8s.io/docs/user/configuration/) and [known issues](https://kind.sigs.k8s.io/docs/user/known-issues/)
- [Introduction to dev containers](https://docs.github.com/en/codespaces/setting-up-your-project-for-codespaces/adding-a-dev-container-configuration/introduction-to-dev-containers) in GitHub Codespaces
- [Developing inside a Container](https://code.visualstudio.com/docs/devcontainers/containers) in VS Code
- [Docker daemon troubleshooting](https://docs.docker.com/engine/daemon/troubleshoot/) and [multi-platform builds](https://docs.docker.com/build/building/multi-platform/)
- Related handbook commands: `/platform-skills:start` for which commands to run next

[//]: # (full-plugin-only)

- AI agent configuration: `/platform-skills:setup-agents`

[//]: # (/full-plugin-only)
