---
title: Trivy
custom_edit_url: null
---

# Trivy Reference

Covers all `/platform-skills:trivy` mode logic: bootstrap (install check), per-mode execution, severity gating, output formats, `.trivyignore` / `trivy.yaml` config, private registries, and the Trivy Operator via Flux HelmRelease.

---

## Tool Ownership Boundary

| Concern | Authoritative tool |
|---|---|
| Container image CVEs | **Trivy** |
| Filesystem / repo scan (vuln + secret + license) | **Trivy** |
| Secret scanning | **Trivy** |
| SBOM vulnerability scanning | **Trivy** (`trivy sbom`) |
| Live cluster image CVEs (continuous) | **Trivy Operator** |
| IaC misconfig (Terraform, GHA, Helm) | Checkov → `/platform-skills:checkov` |
| K8s manifest admission posture | Kyverno CLI → `/platform-skills:kyverno` |
| SBOM generation + attestation | Syft + Cosign → `/platform-skills:supply-chain` |
| Image signing / SLSA | Cosign → `/platform-skills:supply-chain` |

---

## Bootstrap

### Local install

Install Trivy with a method from the [official installation guide](https://trivy.dev/docs/latest/getting-started/installation/), and check the download as [Trivy's signature verification page](https://trivy.dev/docs/latest/getting-started/signature-verification/) describes. Don't install it on the user's behalf: if `trivy` is missing, point the user to that guide. Then confirm the version:

```bash
trivy --version   # expect >= 0.50.0
```

### CI (GitHub Actions)

```yaml
- name: Install Trivy
  uses: aquasecurity/setup-trivy@81e514348e19b6112ce2a7e3ecbafe19c1e1f567  # v0.3.1
  with:
    version: v0.77.0   # the default is latest; pin it
```

Or use the official action (pinned to SHA):

```yaml
- uses: aquasecurity/trivy-action@ed142fd0673e97e23eac54620cfb913e5ce36c25  # v0.36.0
```

### Minimum version guard

```bash
MIN_VERSION="0.50.0"
CURRENT=$(trivy --version | awk '/Version:/{print $2}')
# sort -V is GNU-only; use dot-field integer comparison for macOS/Linux portability
version_gte() {
  local IFS=. a b
  read -ra a <<< "$1"; read -ra b <<< "$2"
  for i in 0 1 2; do
    local av=${a[$i]:-0} bv=${b[$i]:-0}
    (( av > bv )) && return 0; (( av < bv )) && return 1
  done
  return 0  # versions are equal — guard passes
}
if ! version_gte "$CURRENT" "$MIN_VERSION"; then
  echo "ERROR: trivy >= $MIN_VERSION required (found $CURRENT)" >&2
  exit 1
fi
```

---

## Mode: image

Scan a container image for OS package and library CVEs.

### One-shot (CLI)

```bash
trivy image \
  --severity HIGH,CRITICAL \
  --format table \
  ghcr.io/org/image:tag
```

### CI severity gate (exit-code 1 = fail build)

```bash
trivy image \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  --format sarif \
  --output trivy-results.sarif \
  ghcr.io/org/image:tag
```

### Full GitHub Actions job

```yaml
jobs:
  trivy-scan:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      security-events: write   # upload SARIF to code scanning
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1

      - name: Run Trivy image scan
        uses: aquasecurity/trivy-action@ed142fd0673e97e23eac54620cfb913e5ce36c25  # v0.36.0
        with:
          image-ref: ghcr.io/${{ github.repository }}:${{ github.sha }}
          format: sarif
          output: trivy-results.sarif
          exit-code: '1'
          ignore-unfixed: false
          vuln-type: os,library
          severity: HIGH,CRITICAL
```

The scan step writes `trivy-results.sarif` in the job's workspace. To show the findings in the repository's Security tab, the workflow then uploads that file to code scanning with GitHub's SARIF upload action, under `if: always()` so a failed gate still publishes its findings. That upload is what `security-events: write` is for: without it, drop the permission.

[//]: # (full-plugin-only)

```yaml
      - name: Upload SARIF to GitHub Security tab
        if: always()
        uses: github/codeql-action/upload-sarif@536ab0cf61cdc964bbc218ac93b5274e7c297b2c  # v4.39.7
        with:
          sarif_file: trivy-results.sarif
```

[//]: # (/full-plugin-only)

### Private registries

A private image needs access the user already has. Never ask for, paste or handle a registry password or token. Trivy's [private registry docs](https://trivy.dev/docs/latest/advanced/private-registries/) cover each registry.

[//]: # (full-plugin-only)

Trivy reads registry logins on its own, so no command here handles a password or token. Never paste a registry password or token into the chat.

Any registry, on your own machine: sign in to the registry once in your own terminal with Docker's sign-in command. It prompts for the password, so the password stays out of shell history, and with a Docker credential helper it is kept in the OS keychain. Trivy reads Docker's stored logins (Trivy's own registry sign-in writes to the same store), so the scan needs no extra flag: `trivy image registry.example.com/image:tag`.

```bash
# Any registry, on your own machine: log in once. docker login prompts for the password
# (it stays out of shell history) and, with a credential helper, keeps it in the OS keychain.
# Trivy reads Docker's stored logins; `trivy registry login` writes to the same store.
docker login registry.example.com --username YOUR_REGISTRY_USER
trivy image registry.example.com/image:tag
```

```bash
# ECR: Trivy uses the AWS SDK credential chain and takes the region from the registry host.
# IRSA or an instance profile in CI needs nothing more; on your own machine use an SSO profile
aws sso login --profile <profile>
AWS_PROFILE=<profile> trivy image <account-id>.dkr.ecr.eu-north-1.amazonaws.com/image:tag
```

In GitHub Actions, map the token through `env:` and let Trivy read it. For `ghcr.io` Trivy reads `GITHUB_TOKEN` and sends it to `ghcr.io` only:

```yaml
- name: Scan a private GHCR image
  env:
    GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}   # the job needs permissions: packages: read
  run: trivy image ghcr.io/org/image:tag
```

For another registry in CI, log in with that registry's login action first; Trivy reads the login it stores. `TRIVY_USERNAME` / `TRIVY_PASSWORD` also work, but Trivy then offers them to every registry the scan touches, so its docs recommend a stored login instead.

[//]: # (/full-plugin-only)

---

## Mode: fs

Scan a local directory for CVEs, secrets, and license violations in one pass.

```bash
trivy fs \
  --scanners vuln,secret,license \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  .
```

### Scanners available

| Scanner | Finds |
|---|---|
| `vuln` | CVEs in package manifests (go.sum, package-lock.json, requirements.txt, etc.) |
| `secret` | Hardcoded credentials, API keys, tokens |
| `license` | License violations (GPL in commercial code, etc.) |

### Disable specific scanners

```bash
# Vulnerability only — skip secret/license in quick checks
trivy fs --scanners vuln --severity HIGH,CRITICAL .
```

---

## Mode: repo

Scan a remote git repo URL. Trivy clones it internally; no local checkout needed.

```bash
trivy repo \
  --scanners vuln,secret,license \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  https://github.com/org/repo
```

### Private repositories

Scan a local clone of a private repository: Trivy reads a directory without any access of its own. Clone the repository with git as you normally do, then point Trivy at the folder:

```bash
trivy fs --scanners vuln,secret,license ./private-repo
```

[//]: # (full-plugin-only)

In CI, `trivy repo` reads `GITHUB_TOKEN` (`GITLAB_TOKEN` for GitLab) from the environment; map it through `env:`:

```yaml
- name: Scan a private repo
  env:
    GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}   # reaches this repository only; for another repo pass a GitHub App token
  run: trivy repo https://github.com/org/private-repo
```

[//]: # (/full-plugin-only)

---

## Mode: secrets

Scan for hardcoded secrets only (fastest single-concern scan).

```bash
trivy fs \
  --scanners secret \
  --exit-code 1 \
  .
```

### Suppress known false positives

```bash
# .trivyignore — see .trivyignore section below
# Or inline:
trivy fs --scanners secret --ignorefile .trivyignore .
```

### Secret rule sets

Trivy ships built-in rules for: AWS keys, GCP service accounts, GitHub tokens, Stripe, Slack, SendGrid, private keys (RSA/EC/DSA/PGP), connection strings, and more. Custom rules via `trivy.yaml`:

```yaml
# trivy.yaml
secret:
  config: custom-secret-rules.yaml
```

---

## Mode: sbom

Scan an existing Syft-generated SBOM file for known CVEs.
**Do not use Trivy to generate SBOMs** — that is owned by Syft via `/platform-skills:supply-chain`.

```bash
# CycloneDX JSON
trivy sbom \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  sbom.cdx.json

# SPDX JSON
trivy sbom \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  sbom.spdx.json
```

### SBOM vulnerability gate in CI

```yaml
- name: Scan SBOM for CVEs
  run: |
    trivy sbom \
      --severity HIGH,CRITICAL \
      --format sarif \
      --output trivy-sbom.sarif \
      --exit-code 1 \
      sbom.spdx.json
```

The step writes `trivy-sbom.sarif`. The workflow can upload it to code scanning with GitHub's SARIF upload action, under `if: always()`, from a job that has `security-events: write`.

[//]: # (full-plugin-only)

```yaml
- name: Upload SBOM scan results
  if: always()
  uses: github/codeql-action/upload-sarif@536ab0cf61cdc964bbc218ac93b5274e7c297b2c  # v4.39.7
  with:
    sarif_file: trivy-sbom.sarif
```

[//]: # (/full-plugin-only)

---

## Mode: k8s

### One-shot cluster scan (requires kubectl context)

`trivy k8s` scans the cluster of the current kubectl context. A positional argument is read as a context name, so pass one only to scan a different context.

By default `trivy k8s` runs four scanners: `vuln`, `misconfig`, `secret` and `rbac`. This mode is about image CVEs, so pass `--scanners vuln`; it is also faster and keeps the report to what the mode promises.

```bash
# Image CVEs, summary of all workloads
trivy k8s --scanners vuln --report summary

# Full detail — slow on large clusters
trivy k8s --scanners vuln --report all

# Scope to a single namespace
trivy k8s --scanners vuln --include-namespaces production --report summary
```

With `--scanners vuln` this scans images referenced in running pods — it is NOT manifest posture scanning. For manifest posture (does this manifest satisfy Kyverno policies?), use `/platform-skills:kyverno`.

### Trivy Operator — continuous monitoring via Flux HelmRelease

Trivy Operator runs as a Kubernetes controller and continuously scans all workload images, producing `VulnerabilityReport` and `ExposedSecretReport` CRDs per pod.

#### Flux HelmRelease

The HelmRelease reads the `trivy-operator` chart from a Flux `HelmRepository` source named `aquasecurity` in `flux-system`. Point that source at the Aqua Security chart repository that the Trivy Operator installation guide names, with `interval: 24h`.

[//]: # (full-plugin-only)

```yaml
apiVersion: source.toolkit.fluxcd.io/v1
kind: HelmRepository
metadata:
  name: aquasecurity
  namespace: flux-system
spec:
  interval: 24h
  url: https://aquasecurity.github.io/helm-charts/
```

[//]: # (/full-plugin-only)

```yaml
apiVersion: helm.toolkit.fluxcd.io/v2
kind: HelmRelease
metadata:
  name: trivy-operator
  namespace: trivy-system
spec:
  interval: 1h
  install:
    strategy:
      name: RetryOnFailure   # retry without uninstall/rollback on failure
  upgrade:
    strategy:
      name: RetryOnFailure
  chart:
    spec:
      chart: trivy-operator
      version: "0.39.0"
      sourceRef:
        kind: HelmRepository
        name: aquasecurity
        namespace: flux-system
  values:
    trivy:
      ignoreUnfixed: false
      severity: HIGH,CRITICAL
    serviceMonitor:
      enabled: true    # expose Prometheus metrics
    operator:
      scanJobTimeout: 5m
    # Scope to specific namespaces (omit to scan all). This is a top-level chart value, not a key under operator.
    # targetNamespaces: "production,staging"
```

#### Query VulnerabilityReports

```bash
# List all reports
kubectl get vulnerabilityreports -A

# Show a specific workload's CVEs
kubectl get vulnerabilityreport -n production \
  replicaset-app-deployment-abc123 -o yaml

# Count CRITICAL/HIGH across the cluster
kubectl get vulnerabilityreports -A -o json \
  | jq '[.items[].report.summary | (.criticalCount + .highCount)] | add'
```

#### Prometheus metrics (if serviceMonitor enabled)

```promql
# Total CRITICAL CVEs across cluster
sum(trivy_image_vulnerabilities{severity="CRITICAL"})

# Images with any CRITICAL vulnerability
count(trivy_image_vulnerabilities{severity="CRITICAL"} > 0)
```

---

## Severity gating

### Recommended defaults

| Gate | Severity floor | `--ignore-unfixed` | Notes |
|---|---|---|---|
| CI severity gate (block PRs) | `HIGH,CRITICAL` | `false` | Standard — catches exploitables |
| Quick local check | `HIGH,CRITICAL` | `false` | Same as CI for consistency |
| Noisy baseline (brownfield) | `CRITICAL` | `true` | Narrow gate to get started; widen over time |
| License audit | any | N/A | Use `--scanners license` |

**Do not use `CRITICAL` only as a permanent gate.** HIGH CVEs include actively exploited issues (e.g. Log4Shell was initially scored HIGH before CVSS updates).

### Exit codes

| Code | Meaning |
|---|---|
| `0` | No vulnerabilities at or above severity floor |
| `1` | Vulnerabilities found at or above severity floor |
| `2` | Scan error (image not found, auth failure) |

Always check for exit code `2` in CI — a failed scan should not silently pass.

```bash
trivy image --exit-code 1 myimage:latest
rc=$?
if [ $rc -eq 2 ]; then
  echo "ERROR: Trivy scan failed (auth? network?)" >&2
  exit 2
fi
exit $rc
```

---

## Output formats

| Format | Flag | Use case |
|---|---|---|
| Table | `--format table` | Human-readable terminal output |
| JSON | `--format json --output trivy.json` | Downstream processing, dashboards |
| SARIF | `--format sarif --output trivy.sarif` | GitHub Security tab (code scanning) |
| CycloneDX | `--format cyclonedx --output trivy.cdx.json` | SBOM-style output (not recommended — use Syft) |
| GitHub | `--format github` | GitHub dependency graph |

---

## `.trivyignore` — CVE suppression policy

Every suppressed CVE must have:
1. The CVE ID
2. An expiry date
3. A justification

A `.trivyignore` without expiry dates rots silently — the gate becomes meaningless.

```
# .trivyignore
# Format: <CVE-ID> [exp:<YYYY-MM-DD>] [# justification]

CVE-2024-12345 exp:2026-09-01  # OS base-image, no upstream fix yet — review at next base image bump
CVE-2024-67890 exp:2026-07-01  # false positive: internal tool, never exposed to untrusted input
CVE-2025-11111 exp:2026-08-01  # Go stdlib, binary statically linked, not affected by this vector
```

### Detect expired suppressions

```bash
TODAY=$(date +%Y-%m-%d)
while IFS= read -r line; do
  # sed -E is portable (macOS + Linux); grep -oP requires GNU grep
  exp=$(echo "$line" | sed -E 's/.*exp:([0-9]{4}-[0-9]{2}-[0-9]{2}).*/\1/; t; d')
  if [[ -n "$exp" && "$exp" < "$TODAY" ]]; then
    echo "EXPIRED: $line"
  fi
done < .trivyignore
```

---

## VEX: a CVE that does not affect the product

`.trivyignore` hides a CVE until a date. A VEX (Vulnerability Exploitability Exchange) document states that the product is not affected and why, per package, in a format other scanners and your customers can read. Use `.trivyignore` when the CVE applies and you accept it for now. Use VEX when it does not apply at all: the vulnerable code is not in the image, or it is never executed.

Trivy marks VEX support as experimental, so pin the Trivy version in CI before a gate depends on it. OpenVEX works on every target (image, filesystem, repository, SBOM, Kubernetes). CycloneDX VEX works only when the scan target is a CycloneDX SBOM.

**1. Find the package URL (PURL) of the affected package.** Trivy matches a VEX statement by PURL, and the JSON report carries it:

```bash
trivy image --format json --output report.json ghcr.io/acme/payments-api:1.8.2
jq -r '.Results[].Vulnerabilities[]?
       | select(.VulnerabilityID == "CVE-2019-8457")
       | .PkgIdentifier.PURL' report.json
# pkg:deb/debian/libdb5.3@5.3.28%2Bdfsg1-0.8?arch=amd64&distro=debian-11.8
```

**2. Write the OpenVEX document.** Show it to the user and ask before writing the file. The `justification` is the user's statement, never a guess.

```json
{
  "@context": "https://openvex.dev/ns/v0.2.0",
  "@id": "https://acme.example/vex/payments-api-2026-12-12",
  "author": "Acme Platform Security",
  "timestamp": "2026-12-12T10:00:00Z",
  "version": 1,
  "statements": [
    {
      "vulnerability": {"name": "CVE-2019-8457"},
      "products": [
        {
          "@id": "pkg:oci/payments-api?repository_url=ghcr.io%2Facme%2Fpayments-api",
          "subcomponents": [
            {"@id": "pkg:deb/debian/libdb5.3"}
          ]
        }
      ],
      "status": "not_affected",
      "justification": "vulnerable_code_not_in_execute_path"
    }
  ]
}
```

- The product is the image, as a `pkg:oci/` PURL. The subcomponent is the package inside it. A statement with the image alone and no subcomponent suppresses every instance of that CVE in the image.
- A PURL without a version applies to all versions of the package. Add the version to limit the statement to one.
- Trivy filters a finding when the matching statement has `status` set to `not_affected`.

**3. Scan with the document and show what it suppressed.**

```bash
jq empty payments-api.openvex.json    # the file parses as JSON
trivy image --vex payments-api.openvex.json --show-suppressed \
  --severity HIGH,CRITICAL --exit-code 1 ghcr.io/acme/payments-api:1.8.2
```

The scan log prints `Filtered out the detected vulnerability` with the CVE ID, the status and the justification, and `--show-suppressed` adds a table of suppressed findings with their source. Keep `--show-suppressed` in CI so a suppressed CVE stays visible in the job log.

Rules:

1. Commit the VEX file next to `.trivyignore` and review it in pull requests like code.
2. A VEX statement has no expiry date. Re-check it when the package version or the code path it relies on changes.
3. One statement per CVE and package, with the narrowest product and subcomponent that is true.

Sources: [Local VEX files](https://github.com/aquasecurity/trivy/blob/main/docs/guide/supply-chain/vex/file.md) and [filtering](https://github.com/aquasecurity/trivy/blob/main/docs/guide/configuration/filtering.md) in the Trivy documentation.

---

## `trivy.yaml` — persistent config

```yaml
# trivy.yaml (at repo root or $XDG_CONFIG_HOME/trivy/trivy.yaml)
scan:
  scanners:
    - vuln
    - secret
severity:
  - HIGH
  - CRITICAL
ignore-unfixed: false
ignorefile: .trivyignore
format: table
exit-code: 1
```

---

## Vulnerability database: mirrors, caching and air-gapped runs

Trivy ships without its databases and fetches them as OCI images when a scan starts: `trivy-db` (CVEs), `trivy-java-db` (an index used only for JAR scanning) and `trivy-checks` (misconfiguration checks). It tries `mirror.gcr.io/aquasec` first, then `ghcr.io/aquasecurity`. Both are public free infrastructure, so a busy CI fleet or a restricted network sees `FATAL failed to download vulnerability DB`.

**Download once, scan many times.** Run the download as its own step, cache the directory between jobs, and skip the update in the scans:

```bash
trivy image --download-db-only --cache-dir .trivy-cache
trivy image --skip-db-update --cache-dir .trivy-cache \
  --severity HIGH,CRITICAL --exit-code 1 ghcr.io/acme/payments-api:1.8.2
```

A scan with `--skip-db-update` uses whatever database is in the cache, so refresh the cached copy at least daily or new CVEs go unreported.

**Use an internal mirror, keep the public locations as fallback.** `--db-repository` replaces the defaults, so list them again after the mirror. Trivy tries the locations in order and moves on when one answers 429 or 5xx:

```bash
trivy image \
  --db-repository registry.acme.example/security/trivy-db \
  --db-repository mirror.gcr.io/aquasec/trivy-db \
  --db-repository ghcr.io/aquasecurity/trivy-db \
  ghcr.io/acme/payments-api:1.8.2
```

`--java-db-repository` works the same way for the Java index.

[//]: # (full-plugin-only)

`GITHUB_TOKEN` does not raise the limit for database downloads; Trivy's documentation says so explicitly.

[//]: # (/full-plugin-only)

**Air-gapped runner.** Each external call has its own switch, and `--skip-db-update` covers only the first:

```bash
trivy image \
  --skip-db-update --skip-java-db-update --skip-check-update \
  --offline-scan \
  --skip-version-check --disable-telemetry \
  registry.acme.example/payments-api:1.8.2
```

| Flag | What it stops |
|---|---|
| `--skip-db-update` | download of `trivy-db` |
| `--skip-java-db-update` | download of `trivy-java-db` |
| `--skip-check-update` | download of `trivy-checks`; the checks built into the binary are used instead |
| `--offline-scan` | lookups against Maven Central during Java scanning |
| `--skip-version-check`, `--disable-telemetry` | the two separate calls to `check.trivy.dev`; one flag alone does not stop both |

The databases still have to reach the runner: host them in your own registry as Trivy's [self-hosting guide](https://github.com/aquasecurity/trivy/blob/main/docs/guide/advanced/self-hosting.md) describes, and point `--db-repository` at it.

Sources: [databases](https://github.com/aquasecurity/trivy/blob/main/docs/guide/configuration/db.md), [connectivity and air-gap](https://github.com/aquasecurity/trivy/blob/main/docs/guide/advanced/air-gap.md) and [troubleshooting](https://github.com/aquasecurity/trivy/blob/main/docs/guide/references/troubleshooting.md) in the Trivy documentation (v0.77.0).

---

## Common mistakes

| Mistake | Consequence | Fix |
|---|---|---|
| `--exit-code 0` (default) in CI | Gate never fails — silent | Always set `--exit-code 1` |
| `--severity CRITICAL` only | Misses HIGH exploitables | Use `HIGH,CRITICAL` |
| `trivy config` on `.tf` files | Duplicates Checkov; divergent findings | Use Checkov for IaC |
| `trivy image --generate-sbom` | Creates un-attested SBOM; drifts from Syft | Use Syft + Cosign attest |
| `.trivyignore` with no expiry | Suppressions accumulate silently | Enforce exp: dates |
| Scanning manifest files for posture | Reimplements Kyverno rules; diverges | Use `kyverno apply` |
| Not checking exit code 2 | Auth/network failure silently passes | Explicitly check `$?` for `2` |
| `ignore-unfixed: true` as permanent default | Hides un-patchable risk | Use only for brownfield baseline |

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FATAL image pull failed` | No access to the registry from this machine | The user checks their access to the registry; see Private registries |
| `FATAL failed to analyze` | Corrupted layer cache | `trivy clean --scan-cache` then re-run (`trivy image` no longer has `--clear-cache`) |
| `FATAL failed to download vulnerability DB` | Network or proxy blocks `mirror.gcr.io` and `ghcr.io`, or the registry rate limits the runner | Point `--db-repository` at a mirror, or scan with `--skip-db-update` and a database downloaded earlier (see Vulnerability database above). `--offline-scan` does not skip the download |
| Scan very slow on large images | Full image pull | Use `--skip-dirs` to exclude known-clean paths, or scope with `--image-config-scanners` |
| False-positive secrets | Test fixtures, example files | Add to `.trivyignore` with expiry and justification |
| VulnerabilityReport CRDs empty after Operator install | Operator not yet reconciled | `kubectl rollout status deploy/trivy-operator -n trivy-system`; check `kubectl logs` |

[//]: # (full-plugin-only)

| Symptom | Cause | Fix |
|---|---|---|
| `FATAL image pull failed` | Not signed in to the registry | Sign in to the registry in your own terminal (see Private registries); in CI map the token through `env:` (`GITHUB_TOKEN` for `ghcr.io`) |
| `DENIED: denied` on a `ghcr.io/token` URL that names `aquasecurity/trivy-db` | A stored GHCR login or token on the machine has expired, so even the public database pull is refused | The user runs `docker logout ghcr.io` in their own terminal, then scans again |

[//]: # (/full-plugin-only)

---

## Cross-references

- `skills/trivy/SKILL.md` — interactive command (wizard, mode dispatch, agent behavior)
- `references/supply-chain.md` — Cosign image signing, Syft SBOM generation, SLSA provenance
- `references/kyverno.md` — Kyverno admission policies, `kyverno apply` for manifest posture
- `references/checkov.md` — Checkov IaC scanning (Terraform, GHA, Helm)
- `references/runtime-security.md` — Falco for syscall-level threat detection at runtime
- `examples/supply-chain/trivy-image-scan.sh` — production-ready image scan CI script
