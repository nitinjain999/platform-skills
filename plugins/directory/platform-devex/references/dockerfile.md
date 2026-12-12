# Dockerfile Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user's own terminal.

Preview in 2.0.0: a first draft, checked against Docker's documentation on 2026-12-12 but not yet exercised against a live build. Report problems as issues.

How to write, review, harden, slim and debug a Dockerfile and its image build, for the developer who owns the Dockerfile. The interactive workflow is `/platform-devex:dockerfile`.

## Contents

- Scope and conventions
- Review checklist
- Build checks and linting
- Base images and pinning
- Non-root user
- Multi-stage builds and layer order
- Build secrets
- The build context and .dockerignore
- ENTRYPOINT, signals and HEALTHCHECK
- Dockerfiles per stack
- Smaller images and faster builds
- Multi-platform builds
- GitHub Actions
- Troubleshooting
- Not covered in this draft
- Further reading

## Scope and conventions

This guide covers the Dockerfile, the build context and the build command. What runs the image is someone else's: CVE scanning is `/platform-security:trivy`, signing and provenance policy is `/platform-security:supply-chain`, the pod's `securityContext` and probes are `/platform-kubernetes:kubernetes`, and the workflow around the build is `/platform-cicd:github-actions`.

Verified on 2026-12-12 against:

| Source | Version |
|---|---|
| Dockerfile reference (`moby/buildkit`, `frontend/dockerfile/docs/reference.md`) and build check rules | BuildKit v0.35.2 (released 2026-12-10) |
| `docker buildx build`, `du`, `imagetools inspect` reference | Buildx v0.39.1 |
| Docker Build manuals (best practices, secrets, cache, multi-platform, checks, GitHub Actions) | `docker/docs` main branch |
| `docker/build-push-action` | v7.4.0 |
| `docker/setup-buildx-action` | v4.4.1 |
| `docker/login-action` | v4.8.0 |
| `docker/metadata-action` | v6.2.0 |
| `actions/checkout` | v7.0.1 |
| hadolint rule list | v2.16.1 |

- Every `YOUR_...` value is a placeholder. Everything else is an example value (`payments-api`, UID `10001`, `ghcr.io`).
- Building and running locally changes nothing outside the developer's machine. A command that **pushes** an image or commits a workflow is marked mutating and is run only after the owner confirms it.
- No command here reads, prints or stores a credential. Build secrets are mounted at build time and come from the CI platform's secret store.
- Install Docker Engine and Buildx from [Docker's install page](https://docs.docker.com/engine/install/) and hadolint from [its README](https://github.com/hadolint/hadolint#install).

## Review checklist

| # | Check | Why | Tool that reports it |
|---|---|---|---|
| 1 | No secret in `ARG`, `ENV` or a copied file | Build arguments are visible in `docker history` and in max-mode provenance | Build check `SecretsUsedInArgOrEnv` |
| 2 | A non-root `USER` is the last `USER` | A process that needs no privileges should not have them | hadolint `DL3002` |
| 3 | Base image has an explicit tag and a digest | Tags are mutable; a digest gives the same image on every build | hadolint `DL3006`, `DL3007` |
| 4 | Multi-stage: the final stage holds only what runs | Toolchains and sources enlarge the image and what must be patched | Read the final stage |
| 5 | Dependency install before the source copy | A change invalidates every later step | Read the order |
| 6 | `.dockerignore` exists and excludes `.git`, local env files and build output | Smaller context, fewer cache misses, no local file in a `COPY . .` | Build check `CopyIgnoredFile` for the reverse mistake |
| 7 | `COPY` for local files; `ADD` only for a remote artifact with `--checksum` | `ADD` also fetches URLs and unpacks archives | hadolint `DL3020` |
| 8 | Exec-form `ENTRYPOINT` and `CMD` | Shell form runs under `/bin/sh -c`, which does not pass signals | Build check `JSONArgsRecommended`, hadolint `DL3025` |
| 9 | `apt-get update` and `install` in one `RUN`, `--no-install-recommends`, lists removed | A separate `update` layer is cached and goes stale | hadolint `DL3009`, `DL3015` |
| 10 | `HEALTHCHECK` where plain Docker or Compose runs the image | Docker can then report `unhealthy` for a hung process | hadolint `DL3057` (severity `Ignore` by default) |

## Build checks and linting

```bash
docker build --check .                                                          # evaluate checks, execute no build
docker build --check --build-arg "BUILDKIT_DOCKERFILE_CHECK=error=true" .       # fail on any violation
hadolint Dockerfile
hadolint --failure-threshold warning Dockerfile                                 # exit non-zero from warning upward
```

`--check` is shorthand for `--call=check`. An ordinary build also evaluates the checks and prints them as warnings. To make a Dockerfile enforce them itself, put a directive at the top:

```dockerfile
# syntax=docker/dockerfile:1
# check=error=true
```

`# check=skip=JSONArgsRecommended,StageNameCasing` skips named checks; combine the two with a semicolon: `# check=skip=StageNameCasing;error=true`.

Checks worth knowing by name: `SecretsUsedInArgOrEnv`, `JSONArgsRecommended`, `CopyIgnoredFile`, `FromPlatformFlagConstDisallowed`, `UndefinedVar`, `UndefinedArgInFrom`, `InvalidDefaultArgInFrom`, `WorkdirRelativePath`, `DuplicateStageName`, `RedundantTargetPlatform`.

## Base images and pinning

```dockerfile
# ❌ Mutable: the tag can point to a different image next week
FROM alpine:3.25

# ✅ Pinned: the tag documents the version, the digest fixes the content
FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc
```

The digest above is the one Renovate last set for this guide. Read the current one for the tag you use:

```bash
docker buildx imagetools inspect alpine:3.25     # prints Name, MediaType and Digest
```

A pinned digest also opts out of automatic fixes, so something must raise the update. Docker's documentation names Dependabot with `package-ecosystem: "docker"`; in this handbook that job belongs to `/platform-gitops:renovate`.

## Non-root user

```dockerfile
# ❌ No USER: the process runs as root
COPY --from=build /out/server /server
ENTRYPOINT ["/server"]

# ✅ Numeric user, set after the last step that needs root
COPY --from=build /out/server /server
USER 10001:10001
ENTRYPOINT ["/server"]
```

- Syntax is `USER <user>[:<group>]` or `USER <UID>[:<GID>]`. A numeric UID needs no entry in `/etc/passwd`.
- To create a named account on a Debian-based image, Docker's example is `RUN groupadd -r postgres && useradd --no-log-init -r -g postgres postgres`. Give it an explicit UID and GID when the number matters, because the next free one is assigned otherwise.
- `COPY` and `ADD` create files with UID and GID 0. For a path the process must write to, set ownership in the copy: `COPY --chown=10001:10001 config/ /app/config/`. With `COPY --link`, `--chown` must use numeric IDs.
- Do not install `sudo`. Avoid switching `USER` back and forth.
- A pod that sets `runAsNonRoot` or `runAsUser` must agree with this UID: `/platform-kubernetes:kubernetes`.

## Multi-stage builds and layer order

Each `FROM` starts a stage. `COPY --from=<stage>` brings an artifact forward and leaves everything else behind. `docker build --target build .` stops at a named stage.

The builder reuses a cached layer only while every earlier instruction matched. For `COPY`, `ADD` and `RUN --mount=type=bind` it compares a checksum of the files (modification time is ignored); for other `RUN` steps it compares the command string only. Once one step misses, every later step runs again. So order from rarely changed to often changed:

Copy or bind-mount `package.json` and `package-lock.json` (or `go.mod` and `go.sum`, or `requirements.txt`) and install first; `COPY . .` comes after. The install layer is then reused until the manifest or lockfile changes.

A `RUN` step is not rerun because time passed. `docker build --pull --no-cache .` rebuilds everything against fresh base images; `--no-cache-filter <stage>` does it for one stage.

## Build secrets

**Problem:** a private registry token is needed during `npm ci` or `go mod download`, and the quick fix is `ARG NPM_TOKEN`.

```dockerfile
# ❌ Persisted: visible in the image history and in max-mode provenance
ARG NPM_TOKEN
RUN npm ci

# ✅ Mounted for one RUN step, never written to a layer
RUN --mount=type=secret,id=npm_token,env=NPM_TOKEN \
    npm ci
```

| Mount option | Meaning |
|---|---|
| `id` | Name of the secret; must match the `id` given to the build |
| `target` | File path; default `/run/secrets/<id>` when `env` is not set |
| `env` | Expose the value as an environment variable for this step (Dockerfile syntax 1.10.0 or later) |
| `required` | `true` fails the step when the secret is missing; default `false` |
| `mode`, `uid`, `gid` | Defaults `0400`, `0`, `0`; set `uid` when the step runs as a non-root user |

The developer supplies the value at build time, from a file or from a variable in their own shell:

```bash
docker build --secret id=npm_token,src=YOUR_TOKEN_FILE .
docker build --secret id=npm_token,env=YOUR_ENV_VAR_NAME .
```

Secret contents are not part of the build cache: changing a secret does not rerun the step. Git over SSH uses `RUN --mount=type=ssh` with `docker buildx build --ssh default .`.

**Blast radius of getting it wrong:** every registry and every machine that pulled the image holds the secret. Rebuilding does not remove it from tags already pushed. **Rollback:** rotate the credential, rebuild, and have the registry owner delete the affected tags. Finding and revoking leaked credentials: `/platform-skills:kingfisher` (a command of the full platform-skills plugin; skip this step if that plugin is not installed).

## The build context and .dockerignore

The context is the directory (or Git URL) given to `docker build`. `COPY` and bind mounts can reach only files inside it. The client removes files that match `.dockerignore` before sending the context.

```text
# .dockerignore
.git
.env
node_modules
dist
tmp*
*.md
!README.md
```

- The file sits in the root of the context. A Dockerfile-specific file named `<Dockerfile name>.dockerignore`, next to that Dockerfile, takes precedence (for example `build.Dockerfile.dockerignore`).
- Patterns follow Go's `filepath.Match`, plus `**` for any number of directories: `**/*.log`. Leading and trailing slashes are ignored. A line starting with `#` is a comment.
- A line that starts with an exclamation mark makes an exception. The last matching line decides, so put exceptions after the rule they override.
- `Dockerfile` and `.dockerignore` may be listed: they are still sent to the builder but can no longer be copied into the image.

## ENTRYPOINT, signals and HEALTHCHECK

```dockerfile
# ❌ Shell form: /bin/sh -c is PID 1, the service never receives SIGTERM
ENTRYPOINT /server --port 8080

# ✅ Exec form: the service is PID 1 and receives the stop signal
ENTRYPOINT ["/server"]
CMD ["--port", "8080"]
```

- With exec-form `ENTRYPOINT`, `CMD` supplies default arguments that `docker run <image> <args>` replaces. Shell-form `ENTRYPOINT` ignores `CMD` and run arguments.
- A wrapper script must end with `exec` so the service replaces the shell.
- `STOPSIGNAL` sets the signal `docker stop` sends; the default is `SIGTERM`.

```dockerfile
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD ["/server", "healthcheck"]
```

Defaults: `--interval=30s`, `--timeout=30s`, `--start-period=0s`, `--start-interval=5s`, `--retries=3`. The command exits 0 for healthy and 1 for unhealthy. `HEALTHCHECK NONE` disables a check inherited from the base image. The `healthcheck` subcommand above stands for whatever check your binary offers; an image without a shell cannot run a shell-form check. Probes for Kubernetes are set in the pod spec: `/platform-kubernetes:kubernetes`.

## Dockerfiles per stack

### Go

```dockerfile
# syntax=docker/dockerfile:1
FROM --platform=$BUILDPLATFORM golang:YOUR_GO_VERSION-alpine@sha256:YOUR_GOLANG_DIGEST AS build
ARG TARGETOS
ARG TARGETARCH
ENV CGO_ENABLED=0
WORKDIR /src
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=bind,source=go.mod,target=go.mod \
    --mount=type=bind,source=go.sum,target=go.sum \
    go mod download
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    --mount=type=bind,target=. \
    GOOS=${TARGETOS} GOARCH=${TARGETARCH} go build -o /out/server ./cmd/server

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc
COPY --from=build /out/server /server
USER 10001:10001
ENTRYPOINT ["/server"]
```

The build stage runs on the builder's own platform and cross-compiles, so a multi-platform build needs no emulation. The final stage has no `RUN`, which keeps that true.

### Node.js

```dockerfile
# syntax=docker/dockerfile:1
FROM node:YOUR_NODE_TAG@sha256:YOUR_NODE_DIGEST AS deps
WORKDIR /app
RUN --mount=type=bind,source=package.json,target=package.json \
    --mount=type=bind,source=package-lock.json,target=package-lock.json \
    --mount=type=cache,target=/root/.npm \
    npm ci

FROM node:YOUR_NODE_TAG@sha256:YOUR_NODE_DIGEST
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .
USER 10001:10001
ENTRYPOINT ["node", "server.js"]
```

`npm ci` needs a `package-lock.json`, fails when it disagrees with `package.json`, and never writes to either file, so read-only bind mounts are enough. `node_modules` must be in `.dockerignore`, or `COPY . .` overwrites the installed tree with the local one.

### Python

```dockerfile
# syntax=docker/dockerfile:1
FROM python:YOUR_PYTHON_TAG@sha256:YOUR_PYTHON_DIGEST
WORKDIR /app
RUN --mount=type=bind,source=requirements.txt,target=/tmp/requirements.txt \
    --mount=type=cache,target=/root/.cache/pip \
    pip install --requirement /tmp/requirements.txt
COPY . .
USER 10001:10001
ENTRYPOINT ["python", "-m", "payments_api"]
```

This is a single stage. Use it when the dependencies need no compiler; a two-stage layout for Python is not in this draft.

**Verify any of the three:** `docker build --check .`, `docker build -t payments-api:dev .`, `docker run --rm payments-api:dev`, then `docker history payments-api:dev` to see what each layer added.

## Smaller images and faster builds

Apply in this order: multi-stage build, dependency install before the source copy, cache mounts, bind mounts for inputs a step only reads, `.dockerignore`, then a smaller pinned base.

Cache mount targets given in Docker's documentation:

| Tool | Mount |
|---|---|
| Go | `--mount=type=cache,target=/go/pkg/mod` and `--mount=type=cache,target=/root/.cache/go-build` |
| npm | `--mount=type=cache,target=/root/.npm` |
| pip | `--mount=type=cache,target=/root/.cache/pip` |
| apt | `--mount=type=cache,target=/var/cache/apt,sharing=locked` and `--mount=type=cache,target=/var/lib/apt,sharing=locked` |

A cache mount persists between builds on the same builder and is never part of the image. `sharing` is `shared` (default), `private` or `locked`. The directory is created with UID and GID 0 and mode `0755` unless `uid`, `gid` and `mode` say otherwise. The build must still succeed with an empty cache: another build or garbage collection may clear it.

Debian-based installs without a cache mount:

```dockerfile
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*
```

A `RUN` with a pipe succeeds when only the last command does. Prefix it with `set -o pipefail &&`, and where the default shell lacks that option use the exec form: `RUN ["/bin/bash", "-c", "set -o pipefail && ..."]`.

Measure before and after: `docker history payments-api:dev` lists each layer with the instruction that created it, `docker buildx du` shows build cache use, and `docker buildx build --progress=plain .` prints full step output, including which steps are `CACHED`.

## Multi-platform builds

```bash
# Mutating: pushes a manifest for both platforms
docker buildx build --platform linux/amd64,linux/arm64 \
  -t YOUR_REGISTRY/payments-api:1.4.0 --push .

# Read-only: which platforms a tag holds
docker buildx imagetools inspect YOUR_REGISTRY/payments-api:1.4.0
```

- Multi-platform images need the containerd image store (the default from Docker Engine 29.0) or a builder created with the `docker-container` driver, whose result is pushed to a registry, not loaded locally.
- BuildKit sets `BUILDPLATFORM`, `TARGETPLATFORM`, `TARGETOS` and `TARGETARCH`. Declare the ones a stage uses with `ARG`.
- `FROM --platform=$BUILDPLATFORM` keeps a compile stage on the builder's native platform. A constant such as `FROM --platform=linux/amd64` forces one platform for every build and is reported by the check `FromPlatformFlagConstDisallowed`.
- A stage that runs `RUN` steps for a foreign platform is emulated with QEMU, which is much slower than a native build.

**Blast radius of the push:** it replaces what the tag points to for every consumer. **Rollback:** push the previous digest to the tag again, or deploy by digest so a moved tag changes nothing.

## GitHub Actions

Each action is pinned to the commit its release tag points to, confirmed through the GitHub API on 2026-12-12.

```yaml
name: image
on:
  push:
    branches: [main]
    tags: ["v*"]
  pull_request:

permissions:
  contents: read
  packages: write      # push to ghcr.io with the job's own token

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
      - uses: docker/setup-buildx-action@f87e5991a6d7451dcb8d9637bfbc97413f497069  # v4.4.1
      - uses: docker/login-action@8aa5831fb8d48d8f76594c7ddde61ae58019f550  # v4.8.0
        if: github.event_name != 'pull_request'
        with:
          registry: ghcr.io
          username: ${{ github.actor }}
          password: ${{ secrets.GITHUB_TOKEN }}
      - id: meta
        uses: docker/metadata-action@dc802804100637a589fabce1cb79ff13a1411302  # v6.2.0
        with:
          images: ghcr.io/${{ github.repository }}
          tags: |
            type=ref,event=branch
            type=ref,event=pr
            type=semver,pattern={{version}}
            type=sha
      - uses: docker/build-push-action@c3c9e263c25d99ce0380d002d59b67737d91b0dc  # v7.4.0
        with:
          context: .
          platforms: linux/amd64,linux/arm64
          push: ${{ github.event_name != 'pull_request' }}
          tags: ${{ steps.meta.outputs.tags }}
          labels: ${{ steps.meta.outputs.labels }}
          cache-from: type=gha
          cache-to: type=gha,mode=max
          provenance: mode=max
          sbom: true
```

| Input | Action | Note |
|---|---|---|
| `context` | build-push-action | Defaults to the Git context, which needs no checkout. `context: .` builds the checked-out tree |
| `push` | build-push-action | Default `false`. Attestations need a push: the runner's local image store cannot load them |
| `cache-from`, `cache-to` | build-push-action | `type=gha` uses the GitHub Actions cache; `mode=max` also exports intermediate layers |
| `provenance` | build-push-action | Added by default: `mode=max` for public repositories, `mode=min` for private ones |
| `sbom` | build-push-action | Not added by default; `true` attaches an SBOM attestation |
| `secrets` | build-push-action | One `id=value` per line, read in the Dockerfile with `--mount=type=secret,id=...` |
| `registry`, `username`, `password` | login-action | `registry` defaults to `docker.io`; the action logs out at the end of the job |
| `images`, `tags` | metadata-action | Outputs `tags` and `labels` feed the build step |

- Drop the `platforms` line for a single-platform image. Keep it only when the Dockerfile cross-compiles as the Go example does; emulated builds in CI are not in this draft.
- **Build secret in CI:** add to the build step `secrets: |` followed by the line `"npm_token=${{ secrets.YOUR_NPM_TOKEN_SECRET }}"`. Never use `build-args` for it: max-mode provenance publishes build arguments with the image.
- **Read-only cache:** GitHub gives triggers such as `pull_request_target` and `issue_comment` read-only cache access, and `cache-to: type=gha` then fails with `error writing layer blob: failed to reserve cache`. Keep `cache-from` and omit `cache-to` there, or add `ignore-error=true` to `cache-to`, which hides every export error.
- **Blast radius:** the first run on `main` publishes `ghcr.io/<owner>/<repo>:main`. **Verify:** `docker buildx imagetools inspect ghcr.io/YOUR_ORG/payments-api:main`. **Rollback:** revert the workflow commit; published tags stay until the package owner deletes them.

Token permissions, triggers and runner hardening: `/platform-cicd:github-actions`. Verifying the attestations at admission: `/platform-security:supply-chain`.

## Troubleshooting

### Problem 1: the build never hits the cache

**Evidence:** `docker buildx build --progress=plain .` and note the first step that is not `CACHED`. In CI, check that `cache-from` is set and that the job may write the cache.

**Common causes:** `COPY . .` above the dependency install; no `.dockerignore`, so `.git` or build output changes the checksum; a build argument that changes per commit and is used early; `SOURCE_DATE_EPOCH` set to a per-commit value, which invalidates `WORKDIR` and all later steps; a new CI runner with no external cache.

**Fix:** reorder as in "Multi-stage builds and layer order", add the `.dockerignore`, move per-commit arguments to the last stage, and add `cache-from` and `cache-to`.

**Validation:** change one source file and rebuild; the install step prints `CACHED`. **Prevention:** review rule 5 and 6 of the checklist. **Rollback:** revert the Dockerfile change; nothing outside the build is affected.

### Problem 2: the container exits with `exec format error`

**Evidence:** `docker buildx imagetools inspect YOUR_REGISTRY/payments-api:TAG` lists the platforms in the tag. Compare with the architecture of the node or machine that runs it.

**Common causes:** built on an arm64 laptop and run on amd64 nodes, or the reverse; `FROM --platform=linux/amd64` hard-coded; a binary cross-compiled without `GOOS` and `GOARCH` from `TARGETOS` and `TARGETARCH`.

**Fix:** build for the platforms that run it, as in "Multi-platform builds". The push is mutating: confirm first.

**Validation:** the inspect output lists every needed platform and the container starts. **Prevention:** build release images in CI, not on a laptop. **Rollback:** point the deployment back at the previous digest.

### Problem 3: `permission denied` after switching to a non-root user

**Evidence:** which path fails, and its owner: `docker run --rm --entrypoint ls payments-api:dev -ln /app` (needs `ls` in the image).

**Common causes:** files copied as UID 0 that the process must write; a directory created by `RUN` as root before `USER`; a secret or cache mount left at its default owner `0` while the step runs as another user.

**Fix:** `COPY --chown=10001:10001` for writable paths; create and own writable directories before `USER`; add `uid=10001` to the mount.

**Validation:** the container starts and `docker run --rm --entrypoint id payments-api:dev` prints UID 10001 (needs `id` in the image). **Prevention:** set `USER` in the first version of the Dockerfile. **Rollback:** revert the Dockerfile; do not "fix" it by removing `USER`.

### Problem 4: `COPY` fails because the file is not found

**Evidence:** `docker build --check .` reports `CopyIgnoredFile` when `.dockerignore` excludes the source. Check the last argument of the build command: that directory is the context, not the Dockerfile's directory.

**Common causes:** a broad pattern such as `*.json` or `dist`; the Dockerfile lives in a subdirectory and is built with `-f` while paths are written relative to the Dockerfile; the file is outside the context.

**Fix:** add an exception line (an exclamation mark, then the path) after the broad rule, write `COPY` paths relative to the context root, or build from the directory that contains the file: `docker build -f services/payments-api/Dockerfile .`

**Validation:** the build passes the `COPY` step. **Prevention:** keep `.dockerignore` next to the context root and review it with the Dockerfile. **Rollback:** revert the change.

### Problem 5: a secret ended up in a layer

**Evidence:** `docker history IMAGE` shows build arguments; `ENV` values are in the image configuration (`docker image inspect IMAGE`). Do not paste either output into a ticket or chat.

**Common causes:** `ARG` or `ENV` carrying a token; a credentials file copied in and deleted in a later layer, which leaves it in the earlier one; a secret passed through `build-args` in CI.

**Fix:** treat the credential as leaked. Rotate it with its owner first. Then switch to `RUN --mount=type=secret`, rebuild, and ask the registry owner to delete the affected tags.

**Validation:** `docker build --check .` no longer reports `SecretsUsedInArgOrEnv`, and the history shows no value. **Prevention:** `# check=error=true` in the Dockerfile so the build fails on it. **Rollback:** none for the leak; rotation is the only remedy.

## Not covered in this draft

- Java, and a two-stage Python layout: no build command or cache path for them was confirmed in Docker's documentation for this draft.
- Emulated multi-platform builds in CI (QEMU setup), native-runner matrix builds, registry and inline cache backends.
- Bake files, Docker Compose builds, Windows containers, rootless and remote builders, Docker Build Cloud.
- Distroless and other third-party minimal bases; choosing one is left to the team.
- Image signing with Cosign and admission policy: `/platform-security:supply-chain`.

## Further reading

- [Dockerfile reference](https://docs.docker.com/reference/dockerfile/) and [Building best practices](https://docs.docker.com/build/building/best-practices/)
- [Build secrets](https://docs.docker.com/build/building/secrets/), [Optimize cache usage in builds](https://docs.docker.com/build/cache/optimize/) and [Multi-platform builds](https://docs.docker.com/build/building/multi-platform/)
- [Checking your build configuration](https://docs.docker.com/build/checks/)
- [docker/build-push-action](https://github.com/docker/build-push-action), [docker/metadata-action](https://github.com/docker/metadata-action), [docker/login-action](https://github.com/docker/login-action), [docker/setup-buildx-action](https://github.com/docker/setup-buildx-action)
- [hadolint](https://github.com/hadolint/hadolint)
- Related handbook commands: `/platform-security:trivy`, `/platform-security:supply-chain`, `/platform-kubernetes:kubernetes`, `/platform-cicd:github-actions`
