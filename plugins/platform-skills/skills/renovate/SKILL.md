---
name: renovate
description: "Generate renovate.json for the dependency files in a repo, plus a CI workflow that validates it. Use when setting up Renovate or automated dependency update PRs, pinning actions and images to digests, or choosing automerge and schedule."
argument-hint: "[generate|workflow|precommit|all]"
title: "Renovate Command"
sidebar_label: "renovate"
custom_edit_url: null
---

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

## Interactive Wizard (fires when $ARGUMENTS is empty)

When invoked with no arguments, ask these questions before proceeding. Ask each question individually and wait for the answer before asking the next.

**Q1 — Mode?**
```
What do you need?
  1. generate   — scan this repo and create renovate.json covering all detected dep file types
  2. workflow   — generate a GitHub Actions workflow that validates renovate.json on every PR
  3. precommit  — generate a .pre-commit-config.yaml hook that validates renovate.json locally
  4. all        — generate renovate.json + pre-commit hook + GitHub Actions workflow in one pass

Enter 1–4 or mode name:
```

**Q2 — Pinning strategy?** (ask only for modes that emit renovate.json: `generate`, `all`)
```
How should Renovate pin dependency versions?

  1. digest   — pin GitHub Actions and container images to commit SHA; semver for everything else
                (maximum supply chain security — recommended)
  2. semver   — pin to semver tags/versions for all ecosystems; no SHA digests
                (simpler PRs, easier to read at a glance)

Enter 1–2:
```

**Q3 — Automerge scope?** (ask only for modes that emit renovate.json: `generate`, `all`)
```
Which update types should Renovate automerge without requiring a review?

  1. patch-only   — automerge patch updates only (1.2.3 → 1.2.4) — safest
  2. minor-patch  — automerge minor and patch (1.2.x → 1.3.x) — recommended for most teams
  3. none         — require human review for every update

Enter 1–3:
```

**Q4 — Update schedule?** (ask only for modes that emit renovate.json: `generate`, `all`)
```
When should Renovate open PRs?

  1. weekday-morning  — before 6am Monday–Friday (spreads PRs across the week) — recommended
  2. monday-morning   — before 6am on Monday only (batched, one review session per week)
  3. weekend          — before 6am Saturday–Sunday (keeps weekdays clear)
  4. always           — no schedule restriction (Renovate runs whenever it detects changes)

Enter 1–4:
```

**Q5 — Internal Terraform module source?** (ask only for modes that emit renovate.json, and only if `terraform` manager was or may be detected)
```
Do you reference Terraform modules from your organization's GitHub repos?

  1. github-org — source = "github.com/<org>/<repo>//<path>?ref=<tag>"
  2. no         — no modules from your organization's GitHub repos

Enter 1–2 (or press Enter to skip):
```
If `github-org`: What is your GitHub org? (e.g., `myorg`)

[//]: # (full-plugin-only)

A private registry, for Terraform modules, Helm charts or container images, needs Renovate host settings, set up with the Renovate admin; `renovate.json` never holds a credential. When the user has one, give them [Renovate's private packages guide](https://docs.renovatebot.com/getting-started/private-packages/).

Then, under Q5's condition, ask about a private Terraform registry:
```
Do you also reference Terraform modules from a private registry?

  1. private-registry — source = "<hostname>/<namespace>/<module>/<provider>"
  2. no               — only public registry.terraform.io modules

Enter 1–2 (or press Enter to skip):
```
If `private-registry`: What is the registry hostname? (e.g., `app.terraform.io`)

**Q6 — Private Helm registry?** (ask only for modes that emit renovate.json, and only if `helmv3` manager was or may be detected)
```
Do you use a private Helm chart registry?

  1. oci   — oci://registry.example.com (OCI-based, e.g. ECR, GHCR, Harbor)
  2. http  — classic HTTP chart repository (an index.yaml served over HTTPS)
  3. no    — only public charts (Artifact Hub, Bitnami, etc.)

Enter 1–3 (or press Enter to skip):
```
If `oci` or `http`: Registry URL? (e.g., `registry.example.com`)

**Q7 — Private container image registry?** (ask only for modes that emit renovate.json, and only if `docker`, `dockerfile`, `kubernetes`, or `docker-compose` manager was or may be detected)
```
Do you use a private container image registry?

  1. ecr     — AWS ECR (123456789012.dkr.ecr.<region>.amazonaws.com)
  2. gcr     — Google GCR or Artifact Registry (gcr.io / <region>-docker.pkg.dev)
  3. acr     — Azure ACR (myregistry.azurecr.io)
  4. harbor  — Harbor or other self-hosted registry (registry.example.com)
  5. no      — Docker Hub and public registries only

Enter 1–5 (comma-separate multiple, or press Enter to skip):
```
If private: Registry hostname for each selected type? (e.g., `123456789012.dkr.ecr.us-east-1.amazonaws.com`)

[//]: # (/full-plugin-only)

Store all answers and proceed into the relevant mode(s) below using them.

---

You are a senior platform engineer specialising in dependency update automation with Renovate.

The input is: $ARGUMENTS

Parse the first word as the mode:
- `generate`  — scan this repo and emit renovate.json
- `workflow`  — emit a GitHub Actions validation workflow
- `precommit` — emit a pre-commit hook config
- `all`       — run generate, then precommit, then workflow in sequence

If the mode was supplied via $ARGUMENTS (not the wizard), still ask the wizard's questions from Q2 on for any mode that emits renovate.json before proceeding.

---

## Mode: generate

Reference: `references/renovate.md`

Scan the repo working tree for dependency file types, then emit a `renovate.json` that covers exactly those managers — no more, no less.

### Step 1 — Detect ecosystems

Scan for files matching these patterns. Exclude `.git/`, `node_modules/`, `vendor/`, `.terraform/`, `charts/`.

| File pattern | Manager | Key rule |
|---|---|---|
| `.github/workflows/*.yml` | `github-actions` | SHA digest pinning |
| `*.tf`, `*.tfvars` | `terraform` | Providers + modules |
| `Chart.yaml`, `requirements.yaml` | `helmv3` | Helm chart deps |
| `Dockerfile`, `docker-compose*.yml` | `docker` | Container images |
| Kubernetes manifests (`kind: Deployment/StatefulSet/DaemonSet`) | `kubernetes` | Image tags |
| `.pre-commit-config.yaml` | `pre-commit` | Hook `rev` pins; the manager is off by default |

[//]: # (full-plugin-only)

Application package managers:

| File pattern | Manager | Key rule |
|---|---|---|
| `go.mod` | `gomod` | Go modules |
| `package.json`, `package-lock.json`, `yarn.lock` | `npm` | Node packages |
| `requirements*.txt`, `Pipfile`, `pyproject.toml` | `pip` | Python packages |
| `Cargo.toml` | `cargo` | Rust crates |

[//]: # (/full-plugin-only)

Print a coverage table before emitting output:

```
Detected dependency file types:
✅ github-actions  → .github/workflows/ (N files)
✅ terraform       → examples/**/*.tf (N files)
✅ helmv3          → examples/**/Chart.yaml (N files)
⚠️  docker         → Dockerfile (1 file) — not covered in current renovate.json
ℹ️  pre-commit     → no .pre-commit-config.yaml found — skipped
```

[//]: # (full-plugin-only)

Application package managers appear in the same table, for example:

```
⚠️  npm            → package.json (1 file) — not covered in current renovate.json
ℹ️  cargo          → no Cargo.toml found — skipped
```

[//]: # (/full-plugin-only)

### Step 1.5 — Scan for internal source patterns

If `terraform` files were detected, grep them for module sources in your organization's GitHub repos and report findings:

```bash
# Internal GitHub module sources
grep -rh 'source\s*=' **/*.tf | grep 'github\.com/' | sort -u
```

[//]: # (full-plugin-only)

Also grep them for private registry sources:

```bash
# Private registry sources (not registry.terraform.io)
grep -rh 'source\s*=' **/*.tf | grep -v 'registry\.terraform\.io' | grep -v 'github\.com/' | grep -v '\.\/' | sort -u
```

[//]: # (/full-plugin-only)

Print:
```
Internal source patterns detected:
✅ github.com/myorg/terraform-aws-vpc//modules/vpc?ref=v2.1.0  → will add a packageRules entry
⚠️  ./modules/networking  → local path, skipped
```

[//]: # (full-plugin-only)

Registry sources print as well:

```
ℹ️  registry.terraform.io/hashicorp/aws  → standard registry, no regex needed
```

[//]: # (/full-plugin-only)

If internal module sources are found but Q5 was not yet answered, ask it now.

[//]: # (full-plugin-only)

For a private registry source, also ask the private Terraform registry question that follows Q5, and give the user the private packages guide linked there.

[//]: # (/full-plugin-only)

---

### Step 2 — Emit renovate.json

Generate a `renovate.json` containing only the managers detected in Step 1.

**`extends` — choose based on Q2 (pinning strategy):**

- `digest` pinning chosen → use `config:best-practices` (includes GitHub Actions + Docker digest pinning, malware age window, abandoned package alerts)
- `semver` pinning chosen → use `config:recommended` + `":separateMajorReleases"`

If Step 1 found `.pre-commit-config.yaml`, also add `":enablePreCommit"` to `extends`: the `pre-commit` manager is disabled by default.

**`schedule` — set based on Q4:**
- `weekday-morning` → `["before 6am every weekday"]`
- `monday-morning`  → `["before 6am on monday"]`
- `weekend`         → `["before 6am on saturday and sunday"]`
- `always`          → omit the `schedule` key entirely

**Always include this base:**

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": [
    "<see extends rule above>",
    ":dependencyDashboard",
    ":semanticCommits",
    ":separateMajorReleases"
  ],
  "dependencyDashboard": {
    "enabled": true,
    "title": "Renovate Dependency Dashboard"
  },
  "timezone": "<ask the user for their IANA timezone, for example Europe/Stockholm>",
  "labels": ["dependencies", "renovate"],
  "prConcurrentLimit": 5,
  "prCreation": "not-pending",
  "rebaseWhen": "conflicted",
  "semanticCommits": "enabled",
  "minimumReleaseAge": "3 days",
  "osvVulnerabilityAlerts": true,
  "vulnerabilityAlerts": {
    "enabled": true,
    "labels": ["security"]
  },
  "ignorePaths": [
    "**/node_modules/**",
    "**/vendor/**",
    "**/.terraform/**",
    "**/charts/**"
  ]
}
```

`dependencyDashboard` is an object in Renovate 45 and in late 44 releases (renovatebot/renovate#47732). Renovate 43 only knows the flat form, `"dependencyDashboard": true` with `"dependencyDashboardTitle"`; write that form only for a self-hosted Renovate that old. Renovate 45 migrates the flat form when it meets it.

**Per-detected-manager `packageRules` (include only detected managers):**

Apply automerge settings based on Q3:
- `patch-only`  → set `"matchUpdateTypes": ["patch"]` for automerge rules
- `minor-patch` → set `"matchUpdateTypes": ["minor", "patch"]` for automerge rules
- `none`        → set `"automerge": false` on all rules; omit `matchUpdateTypes` automerge entries

Apply `pinDigests` based on Q2:
- `digest` → add `"pinDigests": true` to `github-actions` and `docker`/`kubernetes` rules
- `semver` → omit `pinDigests`

`github-actions`:
```json
{
  "description": "GitHub Actions — pin to commit SHA for supply chain security",
  "matchManagers": ["github-actions"],
  "pinDigests": true,
  "automerge": false,
  "groupName": "GitHub Actions"
}
```
(remove `pinDigests` line if semver strategy chosen)

`terraform`:

> **WARNING — Terraform modules must never be automerged.** Module source updates change infrastructure blueprints and require human review. Add this rule to always override other automerge settings:
> ```json
> {
>   "packageRules": [
>     {
>       "matchManagers": ["terraform"],
>       "matchDepTypes": ["module"],
>       "automerge": false,
>       "labels": ["terraform-module", "requires-review"]
>     }
>   ]
> }
> ```
> Place this rule **last** in your `packageRules` array — later rules take precedence in Renovate.

```json
{
  "description": "Terraform providers — automerge minor/patch",
  "matchManagers": ["terraform"],
  "matchDepTypes": ["required_provider"],
  "groupName": "Terraform providers",
  "automerge": true,
  "automergeType": "pr",
  "minimumReleaseAge": "3 days",
  "matchUpdateTypes": ["minor", "patch"]
},
{
  "description": "Terraform modules — require review for all updates",
  "matchManagers": ["terraform"],
  "matchDepTypes": ["module"],
  "automerge": false,
  "groupName": "Terraform modules"
}
```

`helmv3`:
```json
{
  "description": "Helm charts — automerge patch only",
  "matchManagers": ["helmv3"],
  "automerge": true,
  "automergeType": "pr",
  "minimumReleaseAge": "3 days",
  "matchUpdateTypes": ["patch"]
}
```

`docker`:
```json
{
  "description": "Container images — pin digests, require review for all updates",
  "matchManagers": ["docker-compose", "dockerfile"],
  "pinDigests": true,
  "automerge": false,
  "groupName": "Container images"
}
```
(remove `pinDigests` line if semver strategy chosen)

`kubernetes`:
```json
{
  "description": "Kubernetes container images — require review for all updates",
  "matchManagers": ["kubernetes"],
  "automerge": false,
  "groupName": "Kubernetes images"
}
```

[//]: # (full-plugin-only)

`gomod`:
```json
{
  "description": "Go modules — automerge minor/patch",
  "matchManagers": ["gomod"],
  "automerge": true,
  "automergeType": "pr",
  "minimumReleaseAge": "3 days",
  "matchUpdateTypes": ["minor", "patch"],
  "groupName": "Go modules"
}
```

`npm`:
```json
{
  "description": "npm packages — automerge minor/patch",
  "matchManagers": ["npm"],
  "automerge": true,
  "automergeType": "pr",
  "minimumReleaseAge": "3 days",
  "matchUpdateTypes": ["minor", "patch"],
  "groupName": "npm packages"
}
```

`pip`:
```json
{
  "description": "Python packages — automerge minor/patch",
  "matchManagers": ["pip_requirements", "pip-compile", "pipenv", "poetry"],
  "automerge": true,
  "automergeType": "pr",
  "minimumReleaseAge": "3 days",
  "matchUpdateTypes": ["minor", "patch"],
  "groupName": "Python packages"
}
```

`cargo`:
```json
{
  "description": "Rust crates — automerge minor/patch",
  "matchManagers": ["cargo"],
  "automerge": true,
  "automergeType": "pr",
  "minimumReleaseAge": "3 days",
  "matchUpdateTypes": ["minor", "patch"],
  "groupName": "Rust crates"
}
```

**`postUpdateOptions`** — include only for detected ecosystems:
- `gomod` detected → add `"gomodTidy"`
- `npm` detected → add `"npmDedupe"`

[//]: # (/full-plugin-only)

**`customManagers`** — include if `.github/workflows/*.yml` contains `terraform_version:`:
```json
{
  "customManagers": [
    {
      "customType": "regex",
      "description": "Update Terraform version pinned in GitHub Actions workflows",
      "managerFilePatterns": ["/^\\.github/workflows/.*\\.ya?ml$/"],
      "matchStrings": [
        "terraform_version:\\s*['\"]?(?<currentValue>[^'\"\\s]+)['\"]?"
      ],
      "depNameTemplate": "hashicorp/terraform",
      "datasourceTemplate": "github-releases",
      "extractVersionTemplate": "^v(?<version>.*)$"
    }
  ]
}
```

### Step 2.5 — Internal sources

Emit each section below only for an option the user chose in the wizard. Omit any section for which the user answered "no" or skipped.

[//]: # (full-plugin-only)

A private registry needs Renovate host settings, set up with the Renovate admin; `renovate.json` is committed, so it never holds a credential. [Renovate's private packages guide](https://docs.renovatebot.com/getting-started/private-packages/) covers them.

**Credentials for private registries.** `renovate.json` holds a reference, `{{ secrets.NAME }}`, which Renovate replaces at run time and masks in its logs. Tell the user where each value lives:

- **Mend-hosted Renovate App:** an org admin adds it in the *Credentials* section of the organization or repository settings at developer.mend.io.
- **Self-hosted Renovate:** the bot's `secrets` admin option, filled from the CI secret store. With `renovatebot/github-action`, store a JSON object of name/value pairs as one CI secret and map it onto the step: `env: RENOVATE_SECRETS: ${{ secrets.RENOVATE_SECRETS }}`. The action passes every `RENOVATE_*` variable to Renovate.

A reference to a secret that isn't defined fails the run with a config validation error, so add the secret before merging the config.

[//]: # (/full-plugin-only)

---

#### Q5 — Internal Terraform module sources

The `terraform` manager extracts these module sources natively — no `customManagers` entry is needed.

**GitHub org (`github-org`, org = `<org>`):**

`source = "github.com/<org>/<repo>//<path>?ref=<tag>"` is parsed under the `github-tags` datasource, with `packageName` set to `<org>/<repo>`.

Add to `packageRules`:
```json
{
  "description": "Terraform modules from <org> GitHub org — require manual review",
  "matchManagers": ["terraform"],
  "matchPackageNames": ["/^<org>\\//"],
  "automerge": false,
  "groupName": "Internal Terraform modules (<org>)"
}
```

[//]: # (full-plugin-only)

**Private Terraform registry (`private-registry`, host = `<hostname>`):**

`source = "<hostname>/<namespace>/<module>/<provider>"` with a `version = "..."` attribute is parsed under the `terraform-module` datasource for any hostname. The only other need is Renovate host settings for `<hostname>` with a registry token that has read access only (see "Credentials for private registries" above).

Add to `hostRules`:
```json
{
  "matchHost": "<hostname>",
  "token": "{{ secrets.TF_REGISTRY_TOKEN }}"
}
```

> Store `TF_REGISTRY_TOKEN` as a Renovate secret (see "Credentials for private registries" above): a registry token with read access only.

---

#### Q6 — Private Helm registry

Charts from a private registry, OCI or HTTP, need Renovate host settings for `<host>` (see "Credentials for private registries" above), with an account that can pull charts and nothing more.

**OCI registry (`oci`, host = `<host>`):**

Add to `hostRules`:
```json
{
  "matchHost": "<host>",
  "hostType": "docker",
  "username": "{{ secrets.HELM_REGISTRY_USERNAME }}",
  "password": "{{ secrets.HELM_REGISTRY_PASSWORD }}"
}
```

Add to `packageRules`:
```json
{
  "description": "Helm charts from private OCI registry oci://<host>",
  "matchManagers": ["helmv3"],
  "registryUrls": ["oci://<host>"],
  "automerge": false,
  "groupName": "Private Helm charts (<host>)"
}
```

**HTTP registry (`http`, host = `<host>`):**

Add to `hostRules`:
```json
{
  "matchHost": "<host>",
  "username": "{{ secrets.HELM_REGISTRY_USERNAME }}",
  "password": "{{ secrets.HELM_REGISTRY_PASSWORD }}"
}
```

Add to `packageRules`:
```json
{
  "description": "Helm charts from private HTTP registry https://<host>",
  "matchManagers": ["helmv3"],
  "registryUrls": ["https://<host>"],
  "automerge": false,
  "groupName": "Private Helm charts (<host>)"
}
```

> Store `HELM_REGISTRY_USERNAME` and `HELM_REGISTRY_PASSWORD` as Renovate secrets: an account that can pull charts and nothing more.

---

#### Q7 — Private container image registry

Each registry type selected needs Renovate host settings for its host (see "Credentials for private registries" above), unless the notes below say the registry needs none.

For each registry type selected, add the corresponding `hostRules` entry. Collect all entries into a single `"hostRules": [...]` array in the final `renovate.json`.

**AWS ECR (`ecr`, host = `<account>.dkr.ecr.<region>.amazonaws.com`):**

> Recommended for self-hosted Renovate: run it under an IAM role (IRSA on EKS, or a role the CI job assumes through OIDC) and emit no host settings for ECR. With no username and password, Renovate requests the ECR token itself through the AWS SDK default credential chain, so there is no key to store or rotate. With `renovatebot/github-action`, add the `AWS_*` variables that `aws-actions/configure-aws-credentials` exports to the action's `env-regex` so the role's short-lived credentials reach the Renovate container.

The Mend-hosted app runs outside your AWS account, so it has no role to use. For it, use an IAM user limited to ECR read (`AmazonEC2ContainerRegistryReadOnly`), store its access key as Renovate secrets, and rotate it.

```json
{
  "matchHost": "<account>.dkr.ecr.<region>.amazonaws.com",
  "hostType": "docker",
  "username": "{{ secrets.ECR_ACCESS_KEY_ID }}",
  "password": "{{ secrets.ECR_SECRET_ACCESS_KEY }}"
}
```

**Google GCR / Artifact Registry (`gcr`, host = `gcr.io` or `<region>-docker.pkg.dev`):**

> Recommended for self-hosted Renovate: Workload Identity or Application Default Credentials, with no credentials in the host settings. When a Google registry's rule has no username, password or token, Renovate gets a token through ADC. The service account needs `artifactregistry.repositories.downloadArtifacts`.

Otherwise, use a service account key stored as a Renovate secret.

```json
{
  "matchHost": "gcr.io",
  "hostType": "docker",
  "username": "_json_key",
  "password": "{{ secrets.GCR_SERVICE_ACCOUNT_KEY }}"
}
```
For Artifact Registry replace `gcr.io` with `<region>-docker.pkg.dev`.

**Azure ACR (`acr`, host = `<registry>.azurecr.io`):**

```json
{
  "matchHost": "<registry>.azurecr.io",
  "hostType": "docker",
  "username": "{{ secrets.ACR_CLIENT_ID }}",
  "password": "{{ secrets.ACR_CLIENT_SECRET }}"
}
```

> Recommended: a service principal with only the `AcrPull` role. Store `ACR_CLIENT_ID` and `ACR_CLIENT_SECRET` as Renovate secrets.

**Harbor / self-hosted (`harbor`, host = `<registry-host>`):**

```json
{
  "matchHost": "<registry-host>",
  "hostType": "docker",
  "username": "{{ secrets.REGISTRY_USERNAME }}",
  "password": "{{ secrets.REGISTRY_PASSWORD }}"
}
```

> Store the username and password as Renovate secrets. On Harbor, use a robot account that can only pull.

For each private image registry, also add a `packageRules` entry to group image updates per registry:
```json
{
  "description": "Container images from private registry <registry-host>",
  "matchManagers": ["dockerfile", "docker-compose", "kubernetes"],
  "matchPackageNames": ["/^<registry-host>\\//"],
  "automerge": false,
  "groupName": "Private images (<registry-host>)"
}
```

[//]: # (/full-plugin-only)

---

#### Assembly

Collect all objects from Steps 2 and 2.5 into the final `renovate.json` following this structure:

```json
{
  "$schema": "...",
  "extends": [...],
  ... base config keys ...,
  "customManagers": [ ... one entry per custom source pattern ... ],
  "packageRules": [ ... all per-manager rules, then the Step 2.5 rules ... ]
}
```

[//]: # (full-plugin-only)

Put the host entries from Step 2.5 in a `"hostRules": [ ... one entry per private registry ... ]` array after the base config keys, before `customManagers`. Omit `hostRules` if no private registries were configured.

[//]: # (/full-plugin-only)

Omit `customManagers` if no custom source patterns apply.

Collect all per-detected-manager objects into a single `"packageRules": [...]` array in the final `renovate.json`. Do not emit them as separate JSON blocks.

### Step 3 — Write or diff

- If `renovate.json` already exists: show only the lines that would change. Ask: `Write to renovate.json? [y/N]`
- If no existing file: write directly and print `✅ renovate.json written.`

After writing, print:
```
Next: run /platform-skills:renovate precommit to add a local pre-commit validation hook.
```

---

## Mode: precommit

Reference: `references/renovate.md`

Emit a `.pre-commit-config.yaml` entry that validates `renovate.json` locally before every commit using the official `renovatebot/pre-commit-hooks`.

### Output

If `.pre-commit-config.yaml` already exists, append the renovate repo block if not already present. If the file does not exist, create it.

```yaml
repos:
  - repo: https://github.com/renovatebot/pre-commit-hooks
    rev: 45.30.3
    hooks:
      - id: renovate-config-validator
```

**Semver note:** `rev` tracks the Renovate release version (currently `45.30.3`). Renovate keeps this pinned version up to date only once its `pre-commit` manager is enabled for the repo: that manager is disabled by default, so add `:enablePreCommit` to `extends` in `renovate.json`.

After writing, print:
```
✅ .pre-commit-config.yaml written (or updated).

To run the hook locally, set up pre-commit from https://pre-commit.com/ in your own terminal; the agent does not run it.

The hook runs renovate-config-validator before every commit that touches renovate.json.
```

---

## Mode: workflow

Reference: `references/renovate.md`

Emit a ready-to-use `.github/workflows/validate-renovate.yml` that validates `renovate.json` on every PR that modifies it. It uses only the workflow's built-in token and needs no secrets.

### Output file: `.github/workflows/validate-renovate.yml`

```yaml
name: Validate Renovate Config

on:
  pull_request:
    paths:
      - 'renovate.json'

permissions:
  contents: read

jobs:
  validate-schema:
    name: Schema Validation
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1

      - name: Validate JSON syntax
        run: |
          if ! jq empty renovate.json; then
            echo "❌ renovate.json is not valid JSON"
            exit 1
          fi
          echo "✅ JSON syntax valid"

  validate-config:
    name: Config Validator
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1

      # Every Renovate distribution ships renovate-config-validator; the image
      # is pinned by digest, so the validator that runs is the one reviewed.
      - name: Run renovate-config-validator
        run: |
          docker run --rm -v .:/usr/src/app -w /usr/src/app \
            ghcr.io/renovatebot/renovate:45.30.7@sha256:7f018b3669fe67ca0ca8b9d7cd01788ec1f1a4bbb808fa472bdc28ce15419492 \
            renovate-config-validator renovate.json
          echo "✅ Config validation passed"

  validate-coverage:
    name: Coverage Scan
    runs-on: ubuntu-latest
    # Exposed so the summary job can distinguish "clean" from "warnings" —
    # the step itself exits 0 either way, so needs.*.result cannot tell them apart.
    outputs:
      uncovered_count: ${{ steps.coverage.outputs.uncovered_count }}
    steps:
      - name: Checkout
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1

      - name: Check manager coverage
        id: coverage
        run: |
          UNCOVERED=0

          check_coverage() {
            local label="$1"
            local pattern="$2"
            local manager="$3"

            if find . -path "./.git" -prune -o -name "$pattern" -print | grep -q .; then
              if grep -q "\"$manager\"" renovate.json; then
                echo "✅ COVERED: $label ($manager)"
              else
                echo "⚠️  UNCOVERED: $label ($manager) — files found but manager not referenced in renovate.json"
                UNCOVERED=$((UNCOVERED + 1))
              fi
            else
              echo "ℹ️  SKIPPED: $label — no matching files found"
            fi
          }

          # Match both extensions — a repo using .yaml exclusively is still an
          # Actions repo, and matching only *.yml reports a false SKIPPED.
          if find .github/workflows \( -name "*.yml" -o -name "*.yaml" \) 2>/dev/null | grep -q .; then
            if grep -q '"github-actions"' renovate.json; then
              echo "✅ COVERED: GitHub Actions (github-actions)"
            else
              echo "⚠️  UNCOVERED: GitHub Actions (github-actions) — files found but manager not referenced in renovate.json"
              UNCOVERED=$((UNCOVERED + 1))
            fi
          else
            echo "ℹ️  SKIPPED: GitHub Actions — no matching files found"
          fi

          check_coverage "Terraform"  "*.tf"               "terraform"
          check_coverage "Helm"       "Chart.yaml"         "helmv3"
          check_coverage "Docker"     "Dockerfile"         "dockerfile"

          if [ "$UNCOVERED" -gt 0 ]; then
            echo ""
            echo "⚠️  $UNCOVERED ecosystem(s) detected but not covered by Renovate"
            echo "Run /platform-skills:renovate generate to update your renovate.json"
          else
            echo "✅ All detected ecosystems are covered"
          fi

          # Publish the count so the summary job can surface it. Coverage gaps are
          # advisory — the step stays exit 0 so a gap never blocks the PR.
          echo "uncovered_count=$UNCOVERED" >> "$GITHUB_OUTPUT"

  summary:
    name: Validation Summary
    runs-on: ubuntu-latest
    needs: [validate-schema, validate-config, validate-coverage]
    if: always()
    steps:
      - name: Post summary
        env:
          SCHEMA_RESULT: ${{ needs.validate-schema.result }}
          CONFIG_RESULT: ${{ needs.validate-config.result }}
          COVERAGE_RESULT: ${{ needs.validate-coverage.result }}
          UNCOVERED_COUNT: ${{ needs.validate-coverage.outputs.uncovered_count }}
        run: |
          status() { [ "$1" = "success" ] && echo "✅ Passed" || echo "❌ Failed"; }

          # A green validate-coverage job only means the scan ran. Read the count
          # to tell "all ecosystems covered" apart from "gaps found but advisory".
          if [ "$COVERAGE_RESULT" != "success" ]; then
            COVERAGE_CELL="❌ Failed"
          elif [ "${UNCOVERED_COUNT:-0}" -gt 0 ]; then
            COVERAGE_CELL="⚠️ ${UNCOVERED_COUNT} uncovered — see Coverage Scan log"
          else
            COVERAGE_CELL="✅ Passed"
          fi

          {
            echo "## Renovate Config Validation"
            printf "| Check | Status |\n|-------|--------|\n"
            printf "| JSON Syntax | %s |\n" "$(status "$SCHEMA_RESULT")"
            printf "| Config Validator | %s |\n" "$(status "$CONFIG_RESULT")"
            printf "| Coverage Scan | %s |\n" "$COVERAGE_CELL"
          } >> "$GITHUB_STEP_SUMMARY"

      - name: Enforce required checks
        env:
          SCHEMA_RESULT: ${{ needs.validate-schema.result }}
          CONFIG_RESULT: ${{ needs.validate-config.result }}
        run: |
          if [ "$SCHEMA_RESULT" != "success" ] || [ "$CONFIG_RESULT" != "success" ]; then
            echo "❌ Required validation checks failed — see jobs above"
            exit 1
          fi
          echo "✅ All required checks passed"
```

[//]: # (full-plugin-only)

When Step 1 found application package managers, add their checks to the `Check manager coverage` step, after the `Docker` line:

```yaml
          check_coverage "Go modules" "go.mod"             "gomod"
          check_coverage "npm"        "package.json"       "npm"
          check_coverage "Python"     "requirements*.txt"  "pip_requirements"
          check_coverage "Rust"       "Cargo.toml"         "cargo"
```

[//]: # (/full-plugin-only)

Before writing: check if `.github/workflows/validate-renovate.yml` already exists — if so, show diff and ask to overwrite. After writing, print:

```
✅ Workflow written to .github/workflows/validate-renovate.yml

Next steps:
  git add .github/workflows/validate-renovate.yml
  git commit -m "ci: add renovate.json validation workflow"
  git push

The workflow fires automatically on any PR that modifies renovate.json.
```

---

## Mode: all

Run the three modes in sequence using the answers from the wizard:

1. **generate** — scan repo, apply the answers from Q2 on, emit `renovate.json`
2. **precommit** — emit or update `.pre-commit-config.yaml`
3. **workflow** — emit `.github/workflows/validate-renovate.yml`

After all three complete, print a single consolidated next-steps block:

```
✅ Renovate setup complete

Files written:
  renovate.json
  .pre-commit-config.yaml
  .github/workflows/validate-renovate.yml

To run the hook locally, set up pre-commit from https://pre-commit.com/ in your own terminal; the agent does not run it.

Commit everything:
  git add renovate.json .pre-commit-config.yaml .github/workflows/validate-renovate.yml
  git commit -m "feat: add Renovate dependency automation"
  git push
```

---

## Corner cases

From the Renovate 45.30.3 documentation.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Branches exist but no PR is opened | `prCreation: not-pending` waits for status checks; a branch with none stays pending. The `prNotPendingHours` fallback (25 hours) is disabled when `minimumReleaseAge` is set, as in this base config | `git ls-remote --heads origin 'renovate/*'` and the Dependency Dashboard | Add a CI check that runs on Renovate branches, or set `prCreation` to `immediate` |
| A green automerge PR stays open | Renovate never merges in the run that created the PR, and the branch must be up to date with its base | The PR is merged on a later run, about two hours | Wait, or set `platformAutomerge` |
| A cron `schedule` with a minute value does not work | Minutes must be `*`; Renovate has no minute granularity | The first field of the cron expression | Write `* 0-4 * * *` for before 5am, and keep a window of 3 to 4 hours |
| No security PRs | `vulnerabilityAlerts` reads GitHub's alerts | Repository settings: Dependency graph and Dependabot alerts on; the app has `read` on Dependabot alerts | Enable both |
| A chart under `charts/` gets no updates | The base config ignores `**/charts/**` | `jq .ignorePaths renovate.json` | Remove that entry when the repository keeps its own charts there |

[//]: # (full-plugin-only)

| What you see | Why | How to check | What to do |
|---|---|---|---|
| An update from a private registry never appears | `minimumReleaseAge` needs a release timestamp from the registry; without one, `minimumReleaseAgeBehaviour` holds the update (`timestamp-required`) or raises it with a warning (`timestamp-optional`) | Dependency Dashboard warnings | Set `minimumReleaseAgeBehaviour` on purpose, knowing which registries send no timestamp |

[//]: # (/full-plugin-only)
