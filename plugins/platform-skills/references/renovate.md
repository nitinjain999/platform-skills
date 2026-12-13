---
title: Renovate
custom_edit_url: null
---

# Renovate Reference

Companion to `/platform-skills:renovate`. Deep-dive on managers, presets, security, GitOps integration, internal Terraform modules, custom regex managers, pre-commit hooks, and troubleshooting.

[//]: # (full-plugin-only)

Section 12 covers private registries.

[//]: # (/full-plugin-only)

---

## 1. Manager Catalog

| Manager | File patterns | Notes |
|---|---|---|
| `github-actions` | `.github/workflows/*.yml` | Always `pinDigests: true` — commit SHA instead of tag |
| `terraform` | `*.tf`, `*.tfvars` | Covers `required_providers` and `module` blocks |
| `helmv3` | `Chart.yaml`, `requirements.yaml` | Helm 3 chart dependencies |
| `dockerfile` | `Dockerfile`, `Dockerfile.*` | `FROM` image tags |
| `docker-compose` | `docker-compose*.yml` | Service image tags |
| `kubernetes` | Manifests with `kind: Deployment/StatefulSet/DaemonSet/Job/CronJob` | Container image tags in `spec.containers[].image` |
| `pre-commit` | `.pre-commit-config.yaml` | Hook `rev` pins; disabled by default, so add `:enablePreCommit` to `extends` (section 11) |
| `custom.regex` | Any file via `managerFilePatterns` | Custom version strings — no native manager support |

[//]: # (full-plugin-only)

Application package managers:

| Manager | File patterns | Notes |
|---|---|---|
| `gomod` | `go.mod` | Go module dependencies; use `gomodTidy` in `postUpdateOptions` |
| `npm` | `package.json`, `package-lock.json`, `yarn.lock` | Node packages; use `npmDedupe` in `postUpdateOptions` |
| `pip_requirements` | `requirements*.txt` | Pinned Python packages |
| `pip-compile` | `requirements*.in` | pip-tools input files |
| `pipenv` | `Pipfile`, `Pipfile.lock` | Pipenv-managed projects |
| `poetry` | `pyproject.toml` (Poetry) | Poetry-managed projects |
| `cargo` | `Cargo.toml` | Rust crate dependencies |

[//]: # (/full-plugin-only)

---

## 2. Preset Reference

`config:recommended` includes:

| Preset | Effect |
|---|---|
| `config:recommended` | Base: semantic PR titles, dependency dashboard, labels, schedule |
| `:dependencyDashboard` | Creates a GitHub Issue listing all pending/blocked updates |
| `:semanticCommits` | Commit messages follow Conventional Commits format |
| `:separateMajorReleases` | Major version bumps get their own PR, never grouped |

Useful add-ons:

| Preset | When to add |
|---|---|
| `:pinDigests` | Global digest pinning — prefer scoped to `github-actions` only |
| `:automergeMinor` | Automerge all minor updates — use only if CI is comprehensive |
| `:automergeDigest` | Automerge digest-only updates (no version change) |
| `security:openssf-scorecard` | Adds OpenSSF Scorecard checks to PRs |
| `helpers:pinGitHubActionDigests` | Shorthand for GitHub Actions digest pinning |

---

## 3. Package Rules Patterns

### Automerge strategy by ecosystem

| Ecosystem | Recommended automerge | Reason |
|---|---|---|
| `github-actions` | Never | SHA pinning means every update is significant |
| `terraform` providers | Minor + patch | Providers are stable; breaking changes follow semver |
| `terraform` modules | Never | Module updates may change resource topology |
| `helmv3` | Patch only | Charts may have templating changes in minor |
| `docker`/`kubernetes` | Never | Image updates may include breaking app changes |

[//]: # (full-plugin-only)

| Ecosystem | Recommended automerge | Reason |
|---|---|---|
| `gomod` | Minor + patch | Go semver is well-respected |
| `npm` | Minor + patch | With `minimumReleaseAge: "3 days"` to avoid supply chain risk |
| `pip` | Minor + patch | Same — pin to `minimumReleaseAge` |
| `cargo` | Minor + patch | Cargo semver is well-respected |

[//]: # (/full-plugin-only)

### Grouping recipes

Group related updates into one PR to reduce noise:

```json
{
  "description": "Group all AWS provider updates",
  "matchManagers": ["terraform"],
  "matchPackageNames": ["hashicorp/aws"],
  "groupName": "AWS provider"
},
{
  "description": "Group all patch updates across ecosystems",
  "matchUpdateTypes": ["patch"],
  "matchCurrentVersion": "!/^0/",
  "groupName": "Patch updates",
  "automerge": true,
  "minimumReleaseAge": "3 days"
}
```

### Schedule recipes

Weekly, low disruption:
```json
{ "schedule": ["before 6am on monday"] }
```

Nightly, non-work hours:
```json
{ "schedule": ["after 10pm every weekday"] }
```

Immediate (vulnerability alerts):
```json
{ "schedule": ["at any time"] }
```

### `minimumReleaseAge` for supply chain safety

Always set on automerge rules to prevent typosquatting and freshly-published malicious packages:

```json
{
  "matchUpdateTypes": ["minor", "patch"],
  "automerge": true,
  "minimumReleaseAge": "3 days"
}
```

---

## 4. Dependency Dashboard

Renovate creates a GitHub Issue titled "Renovate Dependency Dashboard" when `dependencyDashboard.enabled` is `true`.

**What it shows:**
- All pending updates grouped by status (Awaiting Schedule / Open PRs / Rate-limited / Ignored)
- Checkboxes to trigger individual updates on-demand

**How to trigger a selective update:**
1. Open the Dependency Dashboard issue
2. Check the box next to the package you want updated now
3. Save the issue — Renovate detects the change within minutes and creates the PR

**How to find the dashboard:** ask the user to open the repository's **Issues** tab and search the open issues for the dashboard's title, or filter them by the label the config gives it.

[//]: # (full-plugin-only)

From a terminal, when the dashboard carries a `renovate` label:

```bash
gh issue list --label "renovate" --state open
```

[//]: # (/full-plugin-only)

**Resetting the dashboard:**
Close and reopen the issue — Renovate recreates it on the next run.

**Enable explicitly** (already in `config:recommended` but good to be explicit):
```json
{
  "dependencyDashboard": {
    "enabled": true,
    "title": "Renovate Dependency Dashboard"
  }
}
```

---

## 5. GitOps Integration

### Renovate vs Flux Image Reflector Controller

Both can update container image references. Running both on the same files causes conflicts.

**Recommended split:**

| Responsibility | Owner |
|---|---|
| Helm chart versions in `HelmRelease` | Renovate (`helmv3` manager) |
| Terraform provider/module versions | Renovate (`terraform` manager) |
| GitHub Actions versions | Renovate (`github-actions` manager) |
| Running workload image tags (Deployment/StatefulSet) | Flux Image Reflector Controller |
| OCI artifact digest pinning in FluxInstance | Flux (`ImagePolicy`) |

[//]: # (full-plugin-only)

| Responsibility | Owner |
|---|---|
| Language dep versions (go.mod, package.json) | Renovate |

[//]: # (/full-plugin-only)

**Rule:** Renovate owns anything in source control that follows semver. Flux Image Reflector owns runtime image tags for deployed workloads where you want continuous delivery without a PR.

**Avoiding conflicts:**

If Flux Image Reflector manages `spec.containers[].image` in a manifest, exclude that manifest from Renovate:

```json
{
  "ignorePaths": [
    "clusters/**",
    "flux-system/**"
  ]
}
```

Or scope the `kubernetes` manager to only non-Flux paths:

```json
{
  "matchManagers": ["kubernetes"],
  "matchFileNames": ["apps/**", "workloads/**"],
  "automerge": false
}
```

---

## 6. Security Hardening

### Digest pinning for GitHub Actions

```json
{
  "matchManagers": ["github-actions"],
  "pinDigests": true
}
```

This converts `uses: actions/checkout@v7` → `uses: actions/checkout@<sha>  # v7.x.x`, making the action tamper-proof.

### OSV vulnerability alerts

```json
{
  "osvVulnerabilityAlerts": true,
  "vulnerabilityAlerts": {
    "enabled": true,
    "labels": ["security"],
    "schedule": ["at any time"]
  }
}
```

`osvVulnerabilityAlerts` uses the OSV database (broader coverage than GitHub Advisory Database).

### `minimumReleaseAge` — supply chain defence

Prevents automerging packages published less than N days ago, reducing exposure to typosquatting and fast-follow malicious releases:

```json
{
  "matchUpdateTypes": ["minor", "patch"],
  "automerge": true,
  "minimumReleaseAge": "3 days"
}
```

[//]: # (full-plugin-only)

### `rangeStrategy: pin`

Pin exact versions instead of ranges for reproducibility:

```json
{
  "matchManagers": ["npm"],
  "rangeStrategy": "pin"
}
```

Use `"bump"` instead if the project publishes a library (ranges in `peerDependencies` must stay flexible).

### Private registry sign-in

A private registry needs Renovate host settings, set up with the Renovate admin; a committed config never holds the credential itself.

```json
{
  "hostRules": [
    {
      "matchHost": "ghcr.io",
      "username": "{{ secrets.GHCR_USERNAME }}",
      "password": "{{ secrets.GHCR_TOKEN }}"
    }
  ]
}
```

Mend no longer accepts encrypted secrets in the repository config. Store the values in the *Credentials* settings of the Mend Renovate App, or in the self-hosted bot's `secrets` admin option. Section 12, Private Registries, shows both.

[//]: # (/full-plugin-only)

---

## 7. Regex Managers

Use `customManagers` (`customType: "regex"`) when no native manager supports the file format.

### Terraform version in GitHub Actions workflows

```json
{
  "customManagers": [
    {
      "customType": "regex",
      "description": "Track Terraform CLI version in workflow YAML",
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

[//]: # (full-plugin-only)

### Tool version in shell scripts

```json
{
  "customManagers": [
    {
      "customType": "regex",
      "description": "Track kubectl version in install scripts",
      "managerFilePatterns": ["/scripts/.*\\.sh$/"],
      "matchStrings": [
        "KUBECTL_VERSION=['\"]?(?<currentValue>[^'\"\\s]+)['\"]?"
      ],
      "depNameTemplate": "kubernetes/kubernetes",
      "datasourceTemplate": "github-releases",
      "extractVersionTemplate": "^v(?<version>.*)$"
    }
  ]
}
```

[//]: # (/full-plugin-only)

### Flux version in documentation

```json
{
  "customManagers": [
    {
      "customType": "regex",
      "description": "Track Flux CLI version in docs",
      "managerFilePatterns": ["/^docs/.*\\.md$/", "/^examples/.*\\.md$/"],
      "matchStrings": [
        "Flux CLI \\((?<currentValue>[^)]+)\\)"
      ],
      "depNameTemplate": "fluxcd/flux2",
      "datasourceTemplate": "github-releases",
      "extractVersionTemplate": "^v(?<version>.*)$"
    }
  ]
}
```

---

## 8. Troubleshooting

### `renovate-config-validator` errors

| Error | Cause | Fix |
|---|---|---|
| `Invalid preset: config:base` | Deprecated preset | Change to `config:recommended` |
| `matchManagers must be array` | Scalar instead of array | `"matchManagers": ["terraform"]` not `"matchManagers": "terraform"` |
| `Unknown option: pinDigest` | Typo — missing `s` | Use `pinDigests` (plural) |
| `extends: invalid` | Preset not found | Check the preset name in [Renovate's preset docs](https://docs.renovatebot.com/presets-config/) |

### Coverage scan false positives

The `/platform-skills:renovate workflow` coverage scan checks for manager name strings in `renovate.json`. False positives occur when:
- A file type is present but intentionally excluded via `ignorePaths`
- A monorepo subdirectory is managed by a separate `renovate.json`

Suppress by adding the path to `ignorePaths` and noting it in the `description` field of the relevant `packageRule`.

### Rate limiting

Renovate enforces `prConcurrentLimit` (open PRs at once) and `prHourlyLimit` (PRs per hour). If updates are being skipped:

```json
{
  "prConcurrentLimit": 10,
  "prHourlyLimit": 0
}
```

Set `prHourlyLimit: 0` to disable hourly cap entirely (use with caution on large repos).

### Dependency Dashboard not appearing

1. Confirm `"dependencyDashboard": { "enabled": true }` is in `renovate.json`
2. Check that the Renovate App has Issues write permission on the repo
3. Trigger a manual run via the App settings or by pushing a trivial change

---

## 9. Internal Terraform Modules

### Internal GitHub org Terraform modules

Module sources of the form `github.com/<org>/<repo>//<path>?ref=<tag>` are handled natively by the `terraform` manager, under the `github-tags` datasource with `packageName` set to `<org>/<repo>` — no custom manager needed. Use `packageRules` to group and gate them:

```json
{
  "packageRules": [
    {
      "matchManagers": ["terraform"],
      "matchPackageNames": ["/^myorg\\//"],
      "automerge": false,
      "groupName": "Internal Terraform modules (myorg)"
    }
  ]
}
```

Replace `myorg` with your GitHub org. Renovate will open PRs that update `?ref=v1.2.3` to the latest tag on the referenced repo.

---

## 10. Custom Regex Managers

Use `customManagers` (`customType: "regex"`) when a dependency version appears in a file format that Renovate's built-in managers do not parse — pinned tool versions in scripts, or version strings in YAML/JSON config files. `regexManagers` and `fileMatch` are deprecated aliases for `customManagers`/`managerFilePatterns` — Renovate auto-migrates them with a `WARN`, but write new configs with the current keys directly. `managerFilePatterns` treats bare strings as globs; existing regex patterns must be wrapped in `/.../ ` delimiters.

### Terraform version pinned in GitHub Actions workflows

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

### Tool versions in `.tool-versions` (asdf)

```json
{
  "customManagers": [
    {
      "customType": "regex",
      "description": "Update tools pinned in .tool-versions (asdf)",
      "managerFilePatterns": ["/^\\.tool-versions$/"],
      "matchStrings": [
        "(?<depName>[a-z0-9_-]+)\\s+(?<currentValue>[\\d\\.]+)"
      ],
      "datasourceTemplate": "github-releases",
      "packageNameTemplate": "asdf-vm/asdf-{{{depName}}}"
    }
  ]
}
```

### kubectl version in CI scripts

```json
{
  "customManagers": [
    {
      "customType": "regex",
      "description": "Update kubectl version pinned in CI scripts",
      "managerFilePatterns": ["/^\\.github/workflows/.*\\.ya?ml$/", "/^scripts/.*\\.sh$/"],
      "matchStrings": [
        "kubectl_version[=:]\\s*['\"]?v?(?<currentValue>[\\d\\.]+)['\"]?"
      ],
      "depNameTemplate": "kubernetes/kubectl",
      "datasourceTemplate": "github-releases",
      "extractVersionTemplate": "^v(?<version>.*)$"
    }
  ]
}
```

### Debugging regex managers

Test your `matchStrings` pattern against actual file content before you merge the config.

[//]: # (full-plugin-only)

With the Renovate CLI installed, a dry run prints what Renovate would extract:

```bash
# Needs the Renovate CLI already installed: https://docs.renovatebot.com/getting-started/running/

# Dry-run against a single file — prints what Renovate would extract
LOG_LEVEL=debug renovate --dry-run --print-config 2>&1 | grep -A5 "customManagers"
```

[//]: # (/full-plugin-only)

Common mistakes:
- Forgetting to double-escape backslashes in JSON strings (`\\s` not `\s`)
- Using `(?<version>)` instead of `(?<currentValue>)` — the named capture must be `currentValue`
- Missing `datasourceTemplate` — required when there is no built-in datasource inference

---

## 11. Pre-commit Hook

Run `renovate-config-validator` locally before every commit using the official pre-commit hook. This catches config errors before they reach CI.

### Setup

Add to `.pre-commit-config.yaml` (create the file if it does not exist):

```yaml
repos:
  - repo: https://github.com/renovatebot/pre-commit-hooks
    rev: 45.30.3
    hooks:
      - id: renovate-config-validator
```

pre-commit's [own documentation](https://pre-commit.com/) shows how to turn the hooks on in a checkout.

[//]: # (full-plugin-only)

Install and activate:

```bash
pre-commit install    # needs pre-commit: https://pre-commit.com/#install
pre-commit run renovate-config-validator --all-files
```

[//]: # (/full-plugin-only)

### Keeping the rev up to date

The `rev` pin tracks the Renovate release version. Renovate updates it through a PR, the same way it updates any other dependency, once its `pre-commit` manager is enabled: that manager is disabled by default, so add `:enablePreCommit` to `extends` in `renovate.json`.

[//]: # (full-plugin-only)

To pin the commit SHA for maximum supply chain security:

```bash
pre-commit autoupdate --freeze
```

This moves each hook to its latest tag and writes the commit SHA, with the tag in a comment:
```yaml
rev: <commit-sha>  # frozen: 45.30.3
```

[//]: # (/full-plugin-only)

[//]: # (full-plugin-only)

---

## 12. Private Registries

A private registry needs Renovate host settings, set up with the Renovate admin; `renovate.json` is committed, so it never holds a credential. [Renovate's private packages guide](https://docs.renovatebot.com/getting-started/private-packages/) covers each registry type.

`renovate.json` holds a reference, `{{ secrets.NAME }}`, never the value. Renovate replaces the reference at run time and masks the value in its logs.

Renovate reads those host settings from `hostRules`, one entry per registry host, as in the examples below.

Where the values live:

| Renovate runs as | Store the value in | Notes |
|---|---|---|
| Mend-hosted Renovate App | *Credentials* section of the organization or repository settings at developer.mend.io | Admin rights needed. Org secrets apply to every repository in the org |
| Self-hosted | The `secrets` admin option (`config.js`, or the `RENOVATE_SECRETS` environment variable as a JSON object) | Fill it from the CI secret store, as below |

Self-hosted with `renovatebot/github-action`: keep the JSON object of name/value pairs in one CI secret and map it onto the step. The action passes every `RENOVATE_*` variable to Renovate:

```yaml
- uses: renovatebot/github-action@0f8f1d776438c9c3eac685549bef128e74fc332d # v48.0.2
  with:
    token: ${{ secrets.RENOVATE_TOKEN }}   # set in your CI secrets, never pasted here
  env:
    RENOVATE_SECRETS: ${{ secrets.RENOVATE_SECRETS }}   # set in your CI secrets: {"TF_REGISTRY_TOKEN": "YOUR_TF_REGISTRY_TOKEN", ...}
```

A `{{ secrets.NAME }}` with no matching secret fails the run with a config validation error. Add the secret before merging the config that references it.

### AWS ECR

**Recommended (self-hosted Renovate):** run Renovate under an IAM role (IRSA on EKS, or a role the CI job assumes through OIDC) and add no host settings for ECR. When no host rule gives a username and password, Renovate calls ECR `GetAuthorizationToken` through the AWS SDK default credential chain, so no key exists to store or rotate. With `renovatebot/github-action`, add the `AWS_*` variables that `aws-actions/configure-aws-credentials` exports (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`, `AWS_REGION`) to the action's `env-regex` input so the role's short-lived credentials reach the Renovate container.

**Mend-hosted app:** it runs outside your AWS account, so it has no role to use. Use an IAM user limited to ECR read (`AmazonEC2ContainerRegistryReadOnly`), store its access key as Renovate secrets, and rotate it.

```json
{
  "hostRules": [
    {
      "matchHost": "123456789012.dkr.ecr.us-east-1.amazonaws.com",
      "hostType": "docker",
      "username": "{{ secrets.ECR_ACCESS_KEY_ID }}",
      "password": "{{ secrets.ECR_SECRET_ACCESS_KEY }}"
    }
  ]
}
```

Renovate treats a username and password on an ECR host as an access key pair and exchanges it for a registry token itself.

### Google GCR / Artifact Registry

**Recommended (self-hosted Renovate):** Workload Identity or Application Default Credentials, with no username, password or token in the host rule. Renovate then gets a token through ADC. Give the service account `artifactregistry.repositories.downloadArtifacts`.

Otherwise, use a service account key stored as a Renovate secret.

```json
{
  "hostRules": [
    {
      "matchHost": "gcr.io",
      "hostType": "docker",
      "username": "_json_key",
      "password": "{{ secrets.GCR_SERVICE_ACCOUNT_KEY }}"
    }
  ]
}
```

For Artifact Registry replace `gcr.io` with `<region>-docker.pkg.dev`.

### Azure ACR

```json
{
  "hostRules": [
    {
      "matchHost": "myregistry.azurecr.io",
      "hostType": "docker",
      "username": "{{ secrets.ACR_CLIENT_ID }}",
      "password": "{{ secrets.ACR_CLIENT_SECRET }}"
    }
  ]
}
```

Use a service principal with only the `AcrPull` role. Store `ACR_CLIENT_ID` and `ACR_CLIENT_SECRET` as Renovate secrets.

### Harbor / self-hosted

```json
{
  "hostRules": [
    {
      "matchHost": "registry.example.com",
      "hostType": "docker",
      "username": "{{ secrets.REGISTRY_USERNAME }}",
      "password": "{{ secrets.REGISTRY_PASSWORD }}"
    }
  ]
}
```

On Harbor, use a robot account that can only pull.

### Private Helm — OCI registry

Charts in a private OCI registry need Renovate host settings for the registry host, with an account that can only pull charts.

```json
{
  "hostRules": [
    {
      "matchHost": "registry.example.com",
      "hostType": "docker",
      "username": "{{ secrets.HELM_REGISTRY_USERNAME }}",
      "password": "{{ secrets.HELM_REGISTRY_PASSWORD }}"
    }
  ],
  "packageRules": [
    {
      "matchManagers": ["helmv3"],
      "registryUrls": ["oci://registry.example.com"],
      "groupName": "Private Helm charts (OCI)"
    }
  ]
}
```

### Private Helm — HTTP registry

Charts in a private HTTP chart repository need Renovate host settings for its host, with an account that can only pull charts.

```json
{
  "hostRules": [
    {
      "matchHost": "charts.example.com",
      "username": "{{ secrets.HELM_REGISTRY_USERNAME }}",
      "password": "{{ secrets.HELM_REGISTRY_PASSWORD }}"
    }
  ],
  "packageRules": [
    {
      "matchManagers": ["helmv3"],
      "registryUrls": ["https://charts.example.com"],
      "groupName": "Private Helm charts (HTTP)"
    }
  ]
}
```

### Private Terraform registry

Module sources of the form `<hostname>/<namespace>/<module>/<provider>` with a `version = "..."` attribute are handled natively by the `terraform` manager for *any* hostname (not just `registry.terraform.io`) via the `terraform-module` datasource — no custom manager needed. A private registry host still needs Renovate host settings with a read-only token.

Add a `hostRules` entry for authentication:

```json
{
  "hostRules": [
    {
      "matchHost": "app.terraform.io",
      "token": "{{ secrets.TF_REGISTRY_TOKEN }}"
    }
  ]
}
```

Store `TF_REGISTRY_TOKEN` as a Renovate secret: a Terraform Cloud team token with read access.

[//]: # (/full-plugin-only)
