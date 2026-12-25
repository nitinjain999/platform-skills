---
name: dockerfile
description: "Preview: write, review, harden, slim and debug Dockerfiles and image builds. Use when asked to review or write a Dockerfile, shrink a huge image, speed up a slow docker build, fix exec format error, permission denied as non-root or COPY failed, or push an image from GitHub Actions."
argument-hint: "[review|write|slim|debug|ci] [Dockerfile path, stack, or error message]"
title: "Dockerfile Command"
sidebar_label: "dockerfile"
custom_edit_url: null
---

# Dockerfile Command

Preview in 2.0.0: a first draft, checked against Docker's documentation on 2026-12-12 but not yet exercised against a live build. Report problems as issues.

Input: `$ARGUMENTS`

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

Write, review, harden, slim and debug Dockerfiles and image builds. Written for the developer who owns the Dockerfile, not for the cluster operator.

## Activation

```
/platform-skills:dockerfile review   # findings by severity, each with the corrected lines
/platform-skills:dockerfile write    # multi-stage Dockerfile plus .dockerignore for Go, Node.js or Python
/platform-skills:dockerfile slim     # smaller image, faster build: cache mounts, bind mounts, ordering, smaller base
/platform-skills:dockerfile debug    # cache never hits, exec format error, permission denied, COPY failed, secret in a layer
/platform-skills:dockerfile ci       # build and push from GitHub Actions with cache, provenance and SBOM
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. review  — read a Dockerfile and report what to fix, most serious first
  2. write   — a new multi-stage Dockerfile and .dockerignore for your stack
  3. slim    — the image is too big or the build is too slow
  4. debug   — a build or a container start fails and you have the error text
  5. ci      — build and push the image from GitHub Actions

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected):
- **review**: `Path to the Dockerfile? Is there a .dockerignore next to the build context?`
- **write**: `Which stack (Go, Node.js, Python)? What starts the service, which port, and which lockfile does the project use?`
- **slim**: `Path to the Dockerfile? Is the problem image size, build time, or both?`
- **debug**: `Paste the exact error and say whether it appears during the build or when the container starts.`
- **ci**: `Which registry and image name? Which platforms (linux/amd64, linux/arm64)? Does the build need a secret?`

---

## Rules for every mode

- Read `references/dockerfile.md` before responding.
- Reading and editing a Dockerfile, a `.dockerignore` or a workflow file in the working tree needs no question, with one exception: before replacing a file that already exists, show the difference and ask. Show `docker build` and `docker run` commands for the user to run. Ask before anything that pushes an image, deletes a tag, or commits or pushes a workflow.
- Never put a secret in `ARG`, `ENV` or a `COPY`. Never ask the user to paste a token and never read a credential file. Build secrets go through `RUN --mount=type=secret`; in CI they come from the platform's secret store.
- A base image is pinned by digest (`name:tag@sha256:...`). `YOUR_GOLANG_DIGEST`, `YOUR_REGISTRY` and every other `YOUR_...` value is a placeholder: ask for it or show how to read it (`docker buildx imagetools inspect IMAGE:TAG` prints the digest). Do not invent a digest.
- Do not write install commands. Docker and Buildx are installed from <https://docs.docker.com/engine/install/>, hadolint from <https://github.com/hadolint/hadolint#install>. If a tool is missing, stop and link the page.

---

## Mode: review

**Triggers:** review my Dockerfile, is this Dockerfile production ready, harden, best practices, lint, hadolint, running as root

1. Read the Dockerfile and the `.dockerignore`. Ask the user to run `docker build --check .` (BuildKit build checks; nothing is built) and, if hadolint is installed, `hadolint Dockerfile`, and to paste the output.

2. Report findings in this order. Each finding has: severity, line, why it matters, and the corrected lines.

| Severity | Finding | Corrected form |
|---|---|---|
| Critical | Secret in `ARG`, `ENV` or a copied file (build check `SecretsUsedInArgOrEnv`) | `RUN --mount=type=secret,id=build_secret,env=BUILD_SECRET make release` |
| High | No `USER`, or the last `USER` is root (hadolint `DL3002`) | `USER 10001:10001` after the last step that needs root |
| High | Base image by mutable tag only, or `latest` (hadolint `DL3006`, `DL3007`) | `FROM alpine:3.25@sha256:<digest>` |
| High | Compiler, package manager cache or source tree in the runtime image | Multi-stage: build in one stage, `COPY --from=build` only the artifact |
| Medium | `COPY . .` before the dependency install, so every edit reinstalls dependencies | Copy or bind-mount the manifest and lockfile first, then the source |
| Medium | No `.dockerignore`, or one that lets `.git`, `.env` or `node_modules` into the context | Add the file; see `write` |
| Medium | Shell-form `ENTRYPOINT` or `CMD` (build check `JSONArgsRecommended`, hadolint `DL3025`) | `ENTRYPOINT ["/server"]`: the process is PID 1 and receives `SIGTERM` |
| Medium | `ADD` for local files (hadolint `DL3020`) | `COPY`; keep `ADD` for a remote artifact with `--checksum` |
| Low | `apt-get update` in its own `RUN`, no `--no-install-recommends`, lists left behind (hadolint `DL3009`, `DL3015`) | One `RUN` with update, install and `rm -rf /var/lib/apt/lists/*` |
| Low | No `HEALTHCHECK` on an image run with plain Docker or Compose | `HEALTHCHECK --interval=30s --timeout=3s CMD ["/server", "healthcheck"]`; Kubernetes probes go in the pod spec |

[//]: # (full-plugin-only)

For the Critical finding with a private npm registry token, the corrected line is `RUN --mount=type=secret,id=npm_token,env=NPM_TOKEN npm ci`.

[//]: # (/full-plugin-only)

3. Close with the output format below. Do not report a finding without its line number.

```
## Dockerfile review: services/payments-api/Dockerfile
Critical: 1   High: 2   Medium: 1   Low: 0

### [Critical] line 14: secret in ARG
Why: build arguments are visible in `docker history` and in max-mode provenance.
Fix: <corrected lines>
Verify: docker build --check .
```

Image CVEs: `/platform-skills:trivy`. Pod `securityContext` that matches the non-root user: `/platform-skills:kubernetes`.

---

## Mode: write

**Triggers:** write a Dockerfile, containerize this app, dockerize, multi-stage, .dockerignore, non-root

Produce two files: `Dockerfile` and `.dockerignore`. If either exists, show the difference and ask before replacing it. Go example (Node.js and Python variants are in the reference):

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

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
COPY --from=build /out/server /server
USER 10001:10001
ENTRYPOINT ["/server"]
```

`.dockerignore` next to it: `.git`, `.env`, `node_modules`, build output such as `dist`, `tmp*`, and `*.md` followed by `!README.md`. Syntax and precedence are in the reference.

- The Alpine digest is the example from Docker's best-practices page. Replace it with the current one before use and let `/platform-skills:renovate` keep it fresh.
- `USER 10001:10001` needs no `/etc/passwd` entry. Files copied without `--chown` are owned by UID and GID 0, which a non-root process can still read and execute.
- **Verify:** `docker build --check .`, then `docker build -t payments-api:dev .` and `docker run --rm payments-api:dev`.

---

## Mode: slim

**Triggers:** image too big, 1 GB image, slow build, npm install runs every time, layer caching, cache mount, smaller base image

Ask the user to run `docker history payments-api:dev` (size per layer) and `docker buildx du` (build cache use), then apply in this order:

| Step | Change | Effect |
|---|---|---|
| 1 | Multi-stage build; the final stage copies only the artifact | Toolchain and sources leave the image |
| 2 | Dependency install before `COPY . .` | A source edit no longer reinstalls dependencies |
| 3 | `RUN --mount=type=cache,target=...` on the package manager's cache directory | A rebuilt layer downloads only what changed; the cache is not in the image |
| 4 | `RUN --mount=type=bind` for files a step only reads | No extra `COPY` layer |
| 5 | `.dockerignore` for `.git`, build output and local dependencies | Smaller context, fewer cache misses |
| 6 | Smaller pinned runtime base | Fewer packages to ship and to patch |

Cache mount targets confirmed in Docker's documentation: Go `/go/pkg/mod` and `/root/.cache/go-build`; Node.js packages `/root/.npm`; pip `/root/.cache/pip`; apt `/var/cache/apt` and `/var/lib/apt`, both with `sharing=locked`. A build must still work when the cache mount is empty.

---

## Mode: debug

**Triggers:** exec format error, permission denied, COPY failed, not found in build context, cache miss, CACHED never appears, secret in image, docker history shows token

Answer in the handbook's shape: **Problem, Evidence to collect, Common causes, Fix, Prevention, Rollback.** Collect evidence before proposing a fix. Full runbooks: `references/dockerfile.md` → Troubleshooting.

| Symptom | First evidence | Usual cause |
|---|---|---|
| Every build reruns the dependency install | `docker buildx build --progress=plain .` and which step is the first without `CACHED` | `COPY . .` sits above the install, so any changed file invalidates it; or no `.dockerignore` |
| `exec format error` when the container starts | `docker buildx imagetools inspect YOUR_REGISTRY/payments-api:TAG` (platforms in the manifest) | Image built for one architecture and run on another; build with `--platform linux/amd64,linux/arm64` |
| `permission denied` after adding `USER` | Owner of the path the process writes to | `COPY` creates files as UID 0; use `COPY --chown=10001:10001` for paths the process writes |
| `COPY` fails: file not found | `docker build --check .` (check `CopyIgnoredFile`) and the context path in the build command | File excluded by `.dockerignore`, or outside the build context |
| A token shows up in the image | `docker history IMAGE` | Secret passed with `ARG` or `ENV`; treat it as leaked and rotate it |

A leaked credential is an incident for its owner: rotate first, then rebuild. Finding and revoking it: `/platform-skills:kingfisher`. Anything outside these five: `/platform-skills:debug`.

---

## Mode: ci

**Triggers:** GitHub Actions docker build, build-push-action, push to ghcr, layer cache in CI, SBOM, provenance, multi-arch in CI

Write `.github/workflows/image.yml`. Show it, then ask before committing or pushing it.

This job builds the image with the GitHub Actions layer cache and publishes nothing: `push` on the build step defaults to `false`, so a run proves that the image builds.

```yaml
permissions:
  contents: read

steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
  - uses: docker/setup-buildx-action@f87e5991a6d7451dcb8d9637bfbc97413f497069  # v4.4.1
  - uses: docker/build-push-action@c3c9e263c25d99ce0380d002d59b67737d91b0dc  # v7.4.0
    with:
      context: .
      cache-from: type=gha
      cache-to: type=gha,mode=max
```

To publish:

- The user adds a login step for the registry before the build step, as the [docker/login-action README](https://github.com/docker/login-action) shows.
- The build step's `push` input is set to true for the events that publish.
- Provenance and an SBOM are published only with a push; the reference lists the inputs.
- A secret never goes in a build argument: max-mode provenance publishes build arguments.

**Blast radius:** a build-only run changes nothing outside the repository's GitHub Actions cache. **Verify:** the workflow run on a pull request passes the build step. **Rollback:** revert the workflow commit.

[//]: # (full-plugin-only)

When the registry is GHCR, the skill can write the publishing workflow with that step already in it: it signs in with the job's own token, pushes on every event except pull requests, and attaches max-mode provenance and an SBOM. Ask before committing it: the first run on `main` publishes an image.

```yaml
permissions:
  contents: read
  packages: write      # push to ghcr.io with the job's own token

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
  - uses: docker/build-push-action@c3c9e263c25d99ce0380d002d59b67737d91b0dc  # v7.4.0
    with:
      context: .
      push: ${{ github.event_name != 'pull_request' }}
      tags: ${{ steps.meta.outputs.tags }}
      labels: ${{ steps.meta.outputs.labels }}
      cache-from: type=gha
      cache-to: type=gha,mode=max
      provenance: mode=max
      sbom: true
```

**Blast radius:** with the reference's triggers, a push to `main` or a `v*` tag publishes to `ghcr.io/<owner>/<repo>`; pull requests build without pushing. Max-mode provenance records build arguments, so a secret passed as a build argument is published with the image. **Verify:** `docker buildx imagetools inspect ghcr.io/YOUR_ORG/payments-api:main` lists the manifest and its attestations. **Rollback:** revert the workflow commit; a published tag stays until its owner deletes it in the registry.

The complete publishing workflow, with triggers and tag rules, is in the reference.

[//]: # (/full-plugin-only)

Triggers, build secrets, multi-platform builds, read-only cache access on untrusted triggers and the build step's inputs are in the reference. Workflow hardening: `/platform-skills:github-actions`. Signing and provenance policy: `/platform-skills:supply-chain`.

---

## Reference

Full guidance: `references/dockerfile.md`

- Image vulnerability scanning: `/platform-skills:trivy`
- Signing, provenance policy and admission: `/platform-skills:supply-chain`
- The pod's `securityContext`, probes and workload hardening: `/platform-skills:kubernetes`
- Workflow hardening and SHA pinning: `/platform-skills:github-actions`
- Not covered in this draft: Java, Bake files, Docker Compose, Windows containers, rootless and remote builders.
