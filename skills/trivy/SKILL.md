---
name: trivy
description: "Scan container images, filesystems, git repositories and SBOMs for CVEs, secrets and license violations with Trivy. Use when asked to scan an image, check for CVEs, find hardcoded secrets in a repo, fail CI on HIGH or CRITICAL CVEs, or set up Trivy Operator."
argument-hint: "[image|fs|repo|secrets|sbom|k8s] [target]"
title: "Trivy Command"
sidebar_label: "trivy"
custom_edit_url: null
---

Scan for vulnerabilities, secrets, and license violations — from local dev to running cluster.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/trivy.md` before responding. It contains all mode logic, bootstrap steps, severity gating, output formats, `.trivyignore` patterns, and the Trivy Operator install via Flux HelmRelease.

## Ownership boundary (enforced at the menu)

| Question | Authoritative command |
|---|---|
| "Is there a misconfig in my Terraform?" | `/platform-skills:checkov` |
| "Will this manifest pass admission?" | `/platform-skills:kyverno` |
| "How do I sign my image / generate an SBOM?" | `/platform-skills:supply-chain` |
| "Is this image safe to ship?" | **this command** |
| "Are there secrets in this repo?" (fast, offline pattern match) | **this command** |
| "Is that secret still live? What can it reach? Revoke it." | `/platform-skills:kingfisher` |
| "What CVEs are running in my cluster?" | **this command** (`k8s` / Operator) |
| "Which of those CVEs are in packages that actually load?" (cluster runs Kubescape) | `/platform-skills:kubescape-operator vulns` — run one CVE operator per cluster, not both |
| "Does this manifest / cluster meet NSA, MITRE, CIS or SOC2?" | `/platform-skills:kubescape` |

---

## Mode dispatch

Parse the first word of `$ARGUMENTS` as the mode. When `$ARGUMENTS` is empty, run the three-layer interactive wizard.

| Mode | What it does |
|---|---|
| `image` | Scan a container image for OS and library CVEs |
| `fs` | Scan a local directory for CVEs, secrets, and license violations |
| `repo` | Scan a remote git repo URL (same as `fs` but clones first) |
| `secrets` | Scan current repo for hardcoded secrets only (`--scanners secret`) |
| `sbom` | Scan an existing Syft-generated SBOM file (`trivy sbom <file>`) |
| `k8s` | Live cluster image-CVE scanning via Trivy Operator (Flux HelmRelease) |
| _(empty)_ | Three-layer interactive wizard |

---

## Three-layer interactive wizard

### Layer 1 — Developer question (intent in their language)

```
What are you trying to find out?
  1. "Is this image safe to ship?"              → image CVE scan
  2. "Are there secrets in this repo/code?"      → secret scan
  3. "What's the full risk of this checkout?"    → fs scan (vuln + secret + license)
  4. "What's running vulnerable in my cluster?"  → live cluster scan (Operator)
  5. "Is this SBOM vulnerable?"                  → SBOM scan (Syft output)

  IaC misconfig?              → /platform-skills:checkov
  Will this manifest pass admission? → /platform-skills:kyverno
  Image signing / SBOM generation?   → /platform-skills:supply-chain

Enter 1–5 or mode name:
```

### Layer 2 — End goal (decides execution shape)

```
What do you want out of it?
  a. A quick answer right now        → CLI one-shot, table output
  b. A pass/fail gate in CI          → exit-code gate + SARIF upload to code scanning
  c. Continuous monitoring           → Trivy Operator via Flux HelmRelease (cluster only)

Enter a, b, or c:
```

### Layer 3 — Concerns (surface trade-offs; ask only where a wrong default causes harm)

```
A few quick settings (press Enter to accept the recommended value):

  • Severity floor [HIGH,CRITICAL]: CRITICAL-only is quieter but misses HIGH exploitables.
    Recommended: HIGH,CRITICAL — enter to accept or type CRITICAL to narrow.

  • --ignore-unfixed [off]: suppresses CVEs with no upstream fix — cuts noise but hides
    un-patchable risk. Enter to keep off, or type 'on' to enable.

  • .trivyignore: every CVE you suppress needs an expiry date and justification, or the
    gate rots silently. Want a template .trivyignore with expiry headers? [y/N]
```

Detected-only prompts (ask silently, only if needed):
- Private registry: if the image ref contains a private host, never ask for a password or token. Ask the user to log in in their own terminal (`docker login <registry>` or `trivy registry login`); Trivy reads the stored login. In CI, map the token through `env:` (see `references/trivy.md` → Private registry auth).
- Large image warning: if `docker inspect` shows > 2 GB, warn before pulling.

Do not pepper with questions. Only prompt where getting it wrong causes real harm.

---

## Mode: image

Scan a container image for OS package and library CVEs.

```bash
trivy image \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  --format table \
  [--ignore-unfixed] \
  <image-ref>
```

Reference: `references/trivy.md` → Mode: image — bootstrap, auth, output formats, SARIF, .trivyignore

---

## Mode: fs

Scan a local filesystem directory for CVEs, secrets, and license violations in one pass.

```bash
trivy fs \
  --scanners vuln,secret,license \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  .
```

Reference: `references/trivy.md` → Mode: fs

---

## Mode: repo

Scan a remote git repo URL (Trivy clones internally; no local clone needed).

```bash
trivy repo \
  --scanners vuln,secret,license \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  https://github.com/<org>/<repo>
```

Reference: `references/trivy.md` → Mode: repo

---

## Mode: secrets

Scan for hardcoded secrets only (API keys, tokens, credentials) across the entire repo.

```bash
trivy fs \
  --scanners secret \
  --exit-code 1 \
  .
```

Reference: `references/trivy.md` → Mode: secrets — secret rule sets, .trivyignore for false positives

---

## Mode: sbom

Scan an existing Syft-generated SBOM file (CycloneDX or SPDX) for known CVEs.
Trivy does not generate SBOMs here — generation is owned by `/platform-skills:supply-chain` (Syft + Cosign attest).

```bash
trivy sbom \
  --severity HIGH,CRITICAL \
  --exit-code 1 \
  sbom.spdx.json
```

Reference: `references/trivy.md` → Mode: sbom

---

## Mode: k8s

Continuous image-CVE monitoring across all cluster workloads via Trivy Operator, deployed through Flux HelmRelease.
This mode is NOT manifest posture scanning — that is owned by `/platform-skills:kyverno`.

```bash
# One-shot cluster scan (requires kubectl context).
# --scanners vuln keeps it to image CVEs; without it the scan also runs misconfig, secret and rbac checks.
trivy k8s --scanners vuln --report summary
```

For continuous monitoring, deploy the Trivy Operator via Flux HelmRelease.
Reference: `references/trivy.md` → Mode: k8s — Trivy Operator Flux HelmRelease, VulnerabilityReport CRDs, Prometheus metrics

---

## Not affected by a CVE (VEX)

When a CVE is real but does not affect the product (the vulnerable code is absent or never runs), record that in an OpenVEX file instead of hiding the CVE in `.trivyignore`. It works with every CVE scan above: `image`, `fs`, `repo`, `sbom` and `k8s`. Show the file and ask before writing it. The reason (`justification`) comes from the user: never invent one.

```bash
trivy image --vex payments-api.openvex.json --show-suppressed <image-ref>
```

Trivy marks VEX support as experimental, so pin the Trivy version in CI before a gate depends on it.

Reference: `references/trivy.md` → VEX: a CVE that does not affect the product

---

## Agent behavior

### Intent classification

Before asking any question, classify from the user's free-text request:

| Intent signals | Mode |
|---|---|
| "scan image", "check image", "CVEs in image", "safe to ship", "image vulnerabilities" | `image` |
| "scan this directory", "scan this code", "full risk", "local scan" | `fs` |
| "scan this repo", "scan github.com/", "remote repo" | `repo` |
| "secrets in code", "hardcoded token", "leaked key", "credentials in repo" | `secrets` |
| "scan sbom", "sbom vulnerabilities", "check syft output", "sbom file" | `sbom` |
| "cluster CVEs", "running vulnerabilities", "trivy operator", "continuous monitoring" | `k8s` |
| "not affected", "we never call that code", "VEX", "false positive CVE" | the scan's own mode, then the VEX section |
| "terraform misconfig", "IaC security", "checkov" | → hand off to `/platform-skills:checkov` |
| "manifest admission", "kyverno policy", "will this manifest pass" | → hand off to `/platform-skills:kyverno` |
| "sign image", "generate sbom", "slsa", "cosign" | → hand off to `/platform-skills:supply-chain` |

### Ask only for missing high-risk inputs

| When to ask | Question |
|---|---|
| `image` mode, image ref not provided | "Which image? (e.g. ghcr.io/org/image:tag or digest)" |
| `sbom` mode, file path not provided | "Path to the SBOM file? (e.g. sbom.spdx.json)" |
| `k8s` mode, goal (b) vs (c) not clear | "CI one-shot scan or deploy the Trivy Operator for continuous monitoring?" |
| Private registry detected | "Are you logged in to this registry? If not, run `docker login <registry>` in your own terminal; don't paste a password or token here." |
| `.trivyignore` has entries without expiry | "These suppressions have no expiry date — add one? (y/N)" |
| A VEX statement is requested | "Why is the product not affected? Your answer becomes the justification in the file." |

These have a fixed answer, so the wizard has no question for them: output format (default table for CLI, sarif for CI) and the bootstrap check (it runs before every scan, only reads the Trivy version and installs nothing). If `trivy` is missing or too old, link the [official installation guide](https://trivy.dev/docs/latest/getting-started/installation/) and stop; never download or install it yourself. Never add `.trivyignore` to `.gitignore` — it must be committed so the suppression policy is shared and reviewable across the repo.

---

## Corner cases

Situations where the normal path gives a wrong or confusing result. Commands for the first five: `references/trivy.md` → Vulnerability database: mirrors, caching and air-gapped runs.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `FATAL failed to download vulnerability DB` in CI or behind a proxy | Trivy pulls its databases as OCI images, first from `mirror.gcr.io/aquasec`, then from `ghcr.io/aquasecurity`. Both are public free infrastructure and can be blocked or rate limited | `trivy image --download-db-only` runs the download alone, so the failure is isolated from the scan | Add an internal mirror with `--db-repository`, or download once and scan with `--skip-db-update` from a cached `--cache-dir` |
| Rate limiting continues after a GitHub token was added | Trivy's documentation states that `GITHUB_TOKEN` does not help with the database rate limit. It only raises the GitHub API limit used by `--vex repo` | The error text: `API rate limit exceeded` is the GitHub API, a failed DB download is the registry | Use a mirror or a cached database as above |
| The internal mirror is down and the scan fails with no fallback | `--db-repository` replaces the default locations, it does not add to them | The scan command lists only the mirror | Repeat the flag: the mirror first, then `mirror.gcr.io/aquasec/trivy-db` and `ghcr.io/aquasecurity/trivy-db`. Trivy falls back in that order on 429 and 5xx responses |
| An air-gapped scan still reaches for the network although `--skip-db-update` is set | That flag covers one database. The Java index, the checks bundle, Maven Central, the version check and telemetry are separate | Which of the flags in the next column the command passes | Add `--skip-java-db-update`, `--skip-check-update`, `--offline-scan`, `--skip-version-check` and `--disable-telemetry` |
| `analyze error: timeout: context deadline exceeded` | The scan timeout defaults to 5 minutes, and Java-heavy images take longer | The image holds many JAR files | Raise it, for example `--timeout 15m` |
| `cache may be in use by another process` when image scans run in parallel | `trivy image` keeps its scan cache on the filesystem under a file lock. `fs` and `sbom` default to a memory cache and are not affected | Two `trivy image` processes share one cache directory | `--cache-backend memory`, or one `--cache-dir` per job (each then downloads its own database) |

---

## Cross-references

- `/platform-skills:checkov` — IaC source and plan-level security scanning (Terraform, GHA, Helm)
- `/platform-skills:kyverno` — Kubernetes admission policy; `kyverno apply` for manifest posture scanning
- `/platform-skills:supply-chain` — image signing (Cosign), SBOM generation and attestation (Syft), SLSA provenance
- `/platform-skills:runtime-security` — Falco syscall-level threat detection (complements CVE scanning)
- `/platform-skills:kingfisher` — live validation, blast-radius mapping, and revocation for anything this command's `secrets` mode flags as a pattern match; also covers platform-wide scanning (GitHub org, S3, Slack, Jira) this command does not
