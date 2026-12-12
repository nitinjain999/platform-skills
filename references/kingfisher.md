---
title: Kingfisher
custom_edit_url: null
---

# Kingfisher Reference

Covers all `/platform-skills:kingfisher` mode logic: bootstrap, scan usage, rule namespaces, direct validation and revocation, baseline management, `kingfisher.yaml` configuration, CI diff-scanning, platform-specific targets, alerting, pre-commit, and exit-code gating.

Kingfisher is a Rust secret scanner from MongoDB. It detects candidate secrets with a SIMD-accelerated regex engine (Vectorscan) and language-aware parsing, then **live-validates** each candidate against the issuing provider's API to tell "a string that looks like a key" apart from "a credential that still authenticates." Optionally it maps the **blast radius** of a validated credential — identity, permissions, reachable resources — and can **revoke** it directly.

**Checked against the Kingfisher `v2.13.0` documentation, the version the examples pin, not against a live run.** In v2.0.0 the built-in rule IDs moved from a `kingfisher.*` namespace to `betterleaks.*` / `veles.*` (see [Rule namespaces and the v2 migration](#rule-namespaces-and-the-v2-migration) below). Version-sensitive claims are marked inline.

## Who runs each command

Read every example in this guide with these three rules:

- **The skill runs only local static scans, and each one carries `--no-validate --redact`.** The target is a path or a local Git checkout on this machine. `--no-validate` means no candidate is sent to a provider; `--redact` replaces each finding's value with a one-way hash, so no secret value is printed into the conversation. An example below that shows a scan without `--no-validate` shows Kingfisher's own behaviour, not what the skill runs.
- **Everything that touches a live credential is for the user's own terminal or their CI.** That is a scan with live validation on (Kingfisher's default), any `--blast-radius` or `--view-report` run, `kingfisher validate`, `kingfisher revoke`, and a scan that sends alerts to a webhook. It is also every scan of a remote target: a Git URL, and each target in [Platform-specific targets](#platform-specific-targets), which is everything that needs a `KF_*` variable or cloud credentials. The skill asks whether the user is authorized, prints the command with `--redact`, never runs it from the conversation, and afterwards asks only for the redacted summary (counts by rule and by outcome, file paths).
- **The skill never reads, prints or passes a credential value.** Values appear only as `YOUR_...` placeholders for the user to fill in. For a platform target the skill names the `KF_*` variable the command needs and leaves setting it to the user: it never sets, reads, echoes or checks the value of one, and never asks the user to paste, export or show a token. Kingfisher reads the variable itself.

---

## Tool Ownership Boundary

Kingfisher owns **finding, validating, mapping, and killing leaked credentials** — wherever they live, not just in a local checkout.

| Question | Authoritative command |
|---|---|
| "Is there a hardcoded-looking secret in this repo?" (fast, pattern-only, bundled with a CVE scan) | `/platform-skills:trivy` `secrets` mode |
| "Is that secret still **live**? What can it reach? Can I kill it?" | **this command** |
| "Did a secret leak into Slack, Jira, Confluence, an S3 bucket, or a GitHub org — not just this one repo?" | **this command** |
| "How should secrets be stored/rotated *inside* my Kubernetes cluster?" (ESO, Sealed Secrets) | `/platform-skills:secrets` |
| "Is my workflow's `secrets:` context usage safe?" (overprovisioned, unredacted, `secrets: inherit`) | `/platform-skills:zizmor` |
| "Is there a CVE in my image or dependencies?" | `/platform-skills:trivy` |
| "How do I sign images or generate an SBOM?" | `/platform-skills:supply-chain` |

**Trivy and Kingfisher are not the same depth of tool.** Trivy's `secrets` scanner is a fast, offline, regex/entropy pass bundled alongside its CVE and license scanning — it tells you a string *matches a secret pattern*. Kingfisher is a dedicated secret-scanning platform: it live-validates candidates against the real provider API, groups by canonical repository for baseline tracking, and can enumerate secrets across GitHub/GitLab/Bitbucket/Gitea/Azure Repos/Hugging Face organizations, Slack, Jira, Confluence, Microsoft Teams, Postman, S3, GCS, and Docker images — then map blast radius and revoke. Reach for Trivy for a quick "does this smell like a secret" pass inside a broader vuln/license scan; reach for Kingfisher when the answer needs to be "yes this key is still active, it can read three S3 buckets, and I just revoked it."

**Zizmor's `secrets:`-context audits and Kingfisher do not overlap.** Zizmor audits how a *workflow definition* references the `secrets` context (whole-context sharing, missing redaction, `secrets: inherit`). It never looks at file contents for an actual leaked string. Kingfisher never looks at workflow YAML semantics. A repo can pass every zizmor secrets audit and still have a live AWS key sitting in a commit from three years ago.

### What Kingfisher structurally cannot see

- **Static candidates still need validation.** Detection finds a string that *matches* a rule; only `--no-validate`-free scanning (the default) or `kingfisher validate` confirms it is still live. A `verified_active` finding is provably dangerous; an `assumed` finding is high-confidence but not network-checked; treat the two differently in a report.
- **Live validation calls the provider.** It needs network access and, for private validators, is subject to that provider's rate limits — the `--validation-rps` / `--validation-rps-rule` flags exist because aggressive validation can itself look like credential-stuffing to the provider.
- **Blast-radius mapping and revocation are privileged operations.** Both authenticate *as the discovered credential* against a live provider. Never run either against an account you are not authorized to inspect or modify.

---

## Bootstrap

Install Kingfisher by following its official installation guide, https://github.com/mongodb/kingfisher/blob/main/docs/INSTALLATION.md, then confirm the version:

```bash
kingfisher --version
```

The guide covers Homebrew, mise, PyPI, Linux packages, Cargo, release binaries, source builds and the container image. Choose with these in mind:

- **Pin a version** (the examples here use `2.13.0`). The scanner's rule catalogue and validators change between releases, so an unpinned install can change what a gate reports without any change on your side.
- **Prefer a package or a release binary to the guide's install scripts.** Those scripts are fetched from `main`, so the one that runs is whatever that branch holds at the time.
- **Verify a release binary before you extract or run it**, as the guide's "Verifying Release Artifacts" section shows.
- **The PyPI package is `kingfisher-bin`**; the command it installs is `kingfisher`. Install it as a tool with your Python tool manager (the user does this, following the Kingfisher install docs).

### Docker

```bash
# Run in your own terminal or CI.
# ghcr.io/mongodb/kingfisher:2.13.0, pinned by digest.
# YOUR_REPO_DIR is the absolute path of the repository to scan.
docker run --rm -v YOUR_REPO_DIR:/src \
  ghcr.io/mongodb/kingfisher@sha256:5c33018a13cf98176e1b00d35b8207940f7421a7d3313fbf1c533989d4bdadf9 \
  scan /src --no-validate --redact
```

**Pin the digest.** `:latest` moves under you — a scan that passed yesterday can behave differently today because the rule catalogue or validator set changed — and a version tag can be moved to different content too. The digest above is the one behind the released `2.13.0` tag; [CI integration](#ci-integration) uses the same one and shows how to read the digest of a newer release. It is the same reason zizmor's `unpinned-images` audit flags `:latest` container references.

---

## Basic scanning

`kingfisher scan` auto-detects whether a path is a Git repo, a directory of many repos, or a plain folder — no extra flag needed.

**Every scan `/platform-skills:kingfisher` runs itself carries `--redact`**, which replaces each finding's value with a one-way hash so a found secret is never printed into the conversation.

**Every scan `/platform-skills:kingfisher` runs itself takes a local path or a local Git checkout and also carries `--no-validate`**, so no candidate is sent to a provider from the conversation and nothing signs in to a remote system. Kingfisher's own default is live validation; a scan with validation on, and any `--blast-radius` scan, is printed for the user to run in their own terminal.

```bash
# What the skill runs: static only, no candidate is sent to a provider
kingfisher scan /path/to/code --no-validate --redact

# Explicitly skip Git commit history, scan only the working tree
kingfisher scan /path/to/code --git-history=none --no-validate --redact

# Pipe text in on stdin, here a build log
cat build.log | kingfisher scan - --no-validate --redact
```

For the user's own terminal:

```bash
# The same scan with live validation, which is Kingfisher's default
kingfisher scan /path/to/code --redact
```

> **Remote clone vs. local checkout give different counts.** A remote URL target clones `--mirror`/bare by default, so only Git history is scanned. A local working-tree target scans the filesystem *and* history, so a secret still present in a tracked file shows up twice — once from the file, once from the commit it entered on. To reproduce remote behavior locally, scan a bare clone or pass `--git-history=none`.

### Validation filters

| Filter | Included outcomes |
|---|---|
| `all` (default) | Every finding, including inconclusive/skipped/inactive/not-attempted |
| `active` | `verified_active` only |
| `actionable` | `verified_active`, `assumed`, and `locally_derived` |

```bash
# In your own terminal: both filters select on a live-validation result
kingfisher scan /path/to/repo --only-valid --redact              # alias for --validation-filter active
kingfisher scan /path/to/repo --validation-filter actionable --redact
```

`--only-valid` and `--validation-filter` are mutually exclusive — pick one. In JSON/JSONL, read `finding.validation.outcome` for automation rather than parsing the human label.

### Output formats

```bash
kingfisher scan . --format json --no-validate --redact | tee kingfisher.json
kingfisher scan . --format toon --no-validate --redact                                    # token-efficient, for LLM/agent consumption
kingfisher scan /path/to/repo --format sarif --output findings.sarif --no-validate --redact
kingfisher scan /path/to/repo --format html --output kingfisher-audit.html --no-validate --redact   # standalone evidence report
```

`pretty` (default), `json`, `jsonl`, `bson`, `toon`, `sarif`, `html`. `toon` exists specifically for LLM/agent callers — it front-loads the scan summary and flattens each finding into a token-cheap row, so prefer it over `json` when *this* command is the consumer.

### Blast radius / access map

```bash
# In your own terminal, after confirming authorization. Never run from the conversation.
kingfisher scan /path/to/repo --blast-radius --redact              # alias: --access-map
kingfisher scan /path/to/repo --view-report --redact                # generate report, launch local viewer, open browser
```

`--blast-radius` authenticates as each validated credential against its provider (AWS, GCP, Azure Storage, Entra ID/Graph, Azure RBAC, Azure DevOps, GitHub, GitLab, Slack, Microsoft Teams) and enriches the report's `access_map` field with the resources and permissions it can reach, grouped when identical. **Use it only when authorized to inspect the target account** — it is an authenticated reconnaissance action against a live account, not a passive read.

### Report viewer

```bash
kingfisher view kingfisher.json                       # opens http://127.0.0.1:7890 and your browser
kingfisher view report1.json report2.jsonl            # merge, dedup by fingerprint
kingfisher view ./reports/                             # ingest a whole directory
kingfisher view gitleaks-report.json                   # also reads Gitleaks and TruffleHog reports
kingfisher view kingfisher.sarif --address 0.0.0.0 --port 9000   # expose from a container
```

The same viewer, as a static hosted page with no server, no install, and nothing leaving the machine: **https://mongodb.github.io/kingfisher/viewer/**. Both accept Kingfisher JSON/JSONL/SARIF, generic SARIF 2.1.0, Gitleaks JSON, and TruffleHog JSON/JSONL — useful for triaging three scanners' output in one place. Imported (non-Kingfisher) reports are display-only: `kingfisher validate`/`revoke` cannot act on a Gitleaks or TruffleHog finding, and generic SARIF carries no `access_map` data.

---

## Rule namespaces and the v2 migration

Kingfisher v2.0.x sources its candidate detector catalogue from **Betterleaks** (`betterleaks.*`), with selected **Veles** detectors (`veles.*`) filling gaps, both fetched and compiled at build time. Kingfisher's own 1.x YAML rule format is still supported, but now only recommended for **private, org-specific** custom rules — write new generally-useful detectors upstream in Betterleaks instead.

```bash
kingfisher rules list          # current catalogue
kingfisher rules compile-cache
kingfisher rules prune-cache --dry-run
kingfisher rules prune-cache
```

**Old `kingfisher.*` rule selectors still resolve, with a warning:**

```console
$ kingfisher scan ./repo --rule kingfisher.aws.1
WARN Rule selector `kingfisher.aws.1` is a Kingfisher 1.x ID. Kingfisher 2.0 renamed the
     built-in catalog; resolving it as `betterleaks.aws` for now. Update your configuration -
     this fallback will be removed in a future release.
```

The alias resolves to the **whole provider family**, not the original single rule (1.x ordinals have no 2.x equivalent). A `kingfisher.*` selector with no known replacement is still a hard error — typos are not silently swallowed. This fallback is scheduled for removal; do not build new automation on `kingfisher.*` IDs.

### Selecting rules

```bash
# Family prefix match: loads every betterleaks.aws-* rule
kingfisher scan /path/to/repo --rule betterleaks.aws --no-validate --redact

# Exact IDs, repeatable, prefix optional for short selectors
kingfisher scan ./repo --no-validate --redact \
  --rule betterleaks.github-pat \
  --rule betterleaks.github-fine-grained-pat \
  --exclude-rule betterleaks.openai-api-key

# The betterleaks. prefix is optional for short selectors
kingfisher scan ./repo --rule github-pat --no-validate --redact
```

No wildcards (`betterleaks.g*` does not work) — use a family prefix instead. `--rule-stats` prints rule performance stats for a scan.

---

## Direct validation and revocation

These act on a single known secret string — no scan, no surrounding file context required.

**The user runs these, in their own terminal.** `/platform-skills:kingfisher` prints them with a `YOUR_...` placeholder and never asks for the value or runs one with it, so the secret stays out of the conversation and its transcript. The user puts the real value in place of the placeholder, or passes `-` in its place to have Kingfisher read it from stdin, which also keeps it out of shell history.

### `kingfisher validate`

```bash
kingfisher validate --rule github-pat "YOUR_GITHUB_TOKEN"

# Read the secret from stdin: in your own terminal, enter the value when the
# command waits for input, then press Enter and Ctrl-D. The value never goes
# into the chat.
kingfisher validate --rule github-pat -

kingfisher validate --rule mongodb-connection-string \
  "YOUR_MONGODB_CONNECTION_STRING"

kingfisher validate --rule aws-access-token \
  --var AWS_SECRET_ACCESS_KEY="YOUR_AWS_SECRET_ACCESS_KEY" \
  "YOUR_AWS_ACCESS_KEY_ID"
```

Use `--arg VALUE` when you don't know a validator's exact template variable name (auto-assigned alphabetically); use `--var NAME=VALUE` when you do, or to override `--arg`. Exit code `0` if any matching rule validates the secret as live, `1` if all are invalid or an error occurred.

### `kingfisher revoke`

**Destructive — this kills a live credential.** Blast radius: anything currently authenticating with that credential loses access the moment revocation succeeds, including production workloads you may not know about. There is no dry-run and no undo; the only rollback is issuing a new credential through the provider and redeploying it.

```bash
kingfisher revoke --rule github-pat "YOUR_GITHUB_TOKEN"

# AWS: secret key positional, access-key ID via --var
kingfisher revoke --rule aws-access-token \
  --var AKID=YOUR_AWS_ACCESS_KEY_ID \
  "YOUR_AWS_SECRET_ACCESS_KEY"

# Custom rule with its own revocation: block
kingfisher revoke --rules-path ./custom-rules.yml --rule custom.provider.token "YOUR_PROVIDER_TOKEN"
```

Betterleaks does not currently ship revocation metadata; Kingfisher maintains a detection-free revocation-capability overlay joined to upstream rule IDs at build time. Exit code `0` on a successful revocation, `1` if all attempts failed or errored. Before running it: confirm with `kingfisher validate` that the credential is still live, confirm who owns it, and confirm rotation is ready to redeploy — revoking first and asking questions later is how an incident response action becomes an outage.

### Self-hosted endpoints (`--endpoint` / `--endpoint-config`)

Route validation/revocation at a self-hosted instance instead of the public SaaS API:

```bash
kingfisher validate --rule github-pat \
  --endpoint github=https://ghe.corp.example.com \
  "YOUR_GITHUB_TOKEN"
```

Supported keys: `github`, `gitlab`, `gitea`, `jira`, `jira-cloud`, `confluence`, `artifactory`. `--endpoint-config FILE` loads a reusable YAML mapping of the same keys. For an internal/private-IP endpoint, pair with `--allow-internal-ips` (see [SSRF protection](#ssrf-protection-and-tls) below).

---

## Baseline: track only new secrets

A baseline records known findings so later scans report only what's new **for the repository it occurred in**. Version 2 (current) is repository-aware — one file can safely cover a whole GitHub org, GitLab group, or a directory of many repos, because each finding is keyed to a canonical repository ID plus fingerprint, not a global fingerprint alone.

```bash
# Create (low confidence is common, to capture every existing candidate)
kingfisher scan /path/to/code --no-validate --redact \
  --confidence low \
  --manage-baseline \
  --baseline-file ./baseline-file.yml

# Use on later scans — repository section is selected automatically
kingfisher scan /path/to/code --baseline-file /path/to/baseline-file.yml --no-validate --redact
```

`--manage-baseline` implies `--no-dedup`, so every repository occurrence is observed for the update. After a multi-repo managed scan, Kingfisher performs one deterministic atomic write once **every** repository worker has finished — a single failed repository leaves the existing baseline untouched rather than partially pruning it. Repositories not included in a given managed run keep their existing section unchanged; repositories that *are* included are replaced with exactly what that run found (so a narrower rule/path selection than last time can silently drop entries — use the same scan scope for baseline creation and management).

Repository IDs are derived from the normalized remote URL (credentials, query strings, transport, and trailing `.git` stripped, host lowercased) — `https://Example.COM/team/repo.git` and `git@example.com:team/repo.git` both become `git://example.com/team/repo`. A non-Git local input falls back to a `local://` ID from the normalized absolute path, so a baseline for a plain directory is tied to that path.

Kingfisher still reads the legacy unversioned `ExactFindings` format read-only; a successful `--manage-baseline` run upgrades it to version 2 in place. Legacy (version 1) fingerprints are global — a match suppresses that fingerprint in *any* scanned repository, which version 2 fixes.

---

## Project configuration: `kingfisher.yaml`

Long CLI invocations are awkward in CI. `kingfisher.yaml` supplies defaults for nearly every scan flag.

**Not auto-discovered.** Pass `--config FILE` explicitly or it is never loaded — a missing or malformed file is a fatal error, not a silent fallback. This is deliberate: auto-discovery would make results depend on the launch directory.

**Precedence:** `CLI flag > environment variable > kingfisher.yaml > built-in default`. List-typed values (rules, excludes, skip-words, webhooks) are **additive** across sources; scalars are default-only, so a CLI flag always wins outright.

Scan-target inputs stay CLI-only by design — they describe *what this run scans*, not project policy: positional paths, `--git-url`, every `--<platform>-user`/`--<platform>-org`/`--<platform>-group`, `--s3-bucket`, `--gcs-bucket`, `--docker-image`, `--jira-url`, `--confluence-url`, `--slack-query`, `--teams-query`, `--postman-*`. Auth tokens stay in environment variables too, never in the config file.

### Generate, don't hand-write

```bash
kingfisher config init \
  --confidence high \
  --redact \
  --exclude vendor/ \
  --exclude '**/node_modules/**' \
  --format sarif \
  --output ./kingfisher.sarif \
  > kingfisher.yaml

kingfisher scan . --config ./kingfisher.yaml --no-validate --redact
kingfisher scan . --config ./kingfisher.yaml --confidence low --no-validate --redact   # per-run override
```

**Never pass `--alert-webhook` to `config init`.** A webhook URL is a bearer credential — anyone who can trigger a call to it can post as your security channel — and `kingfisher.yaml` is meant to be committed. Leave webhooks out of the generated file and inject them at scan time from a CI secret instead, as the [CI pattern](#ci-pattern) below does.

### Full schema

```yaml
scan:
  confidence: medium            # low | medium | high           (--confidence)
  min_entropy: 3.5              # float                          (--min-entropy)
  no_validate: false            # bool                           (--no-validate)
  validation_filter: actionable # all | active | actionable      (--validation-filter)
  redact: false                 # bool                           (--redact)
  no_dedup: false                # bool                          (--no-dedup)
  turbo: false                  # bool                           (--turbo)
  access_map: false             # bool                           (--blast-radius; alias --access-map)
  jobs: 8                       # int                            (--jobs)

rules:
  enabled: ["all"]              # list, additive; replaces synthetic ["all"] if you list your own  (--rule)
  disabled: [betterleaks.github-pat]   # list, additive          (--exclude-rule)
  paths: [./custom-rules/]      # list, additive                 (--rules-path)
  cache_dir: ./.kingfisher-cache # optional path                 (--rule-cache-dir, KF_RULE_CACHE_DIR)

validation:
  timeout: 10                   # seconds, 1..=60                (--validation-timeout)
  rps: 5.0                      # float                          (--validation-rps)
  rps_per_rule: {betterleaks.aws: 1.0}  # map, additive          (--validation-rps-rule)

filters:
  skip_words: [EXAMPLE, PLACEHOLDER]     # list, additive        (--skip-word)
  skip_regex: ['^DUMMY_[A-Z]+$']         # list, additive        (--skip-regex)
  exclude: [vendor/, "**/node_modules/**"]  # list, additive     (--exclude)
  max_file_size_mb: 256.0       # float                          (--max-file-size)
  skip_aws_accounts: []         # list, additive                 (--skip-aws-account)

output:
  format: pretty                 # pretty|json|jsonl|bson|toon|sarif|html  (--format)
  path: ./kingfisher-report.json # path                          (--output)

baseline:
  file: ./baseline.json          # path                          (--baseline-file)
  manage: false                  # bool                          (--manage-baseline)

alerts:
  defaults:
    on: findings                 # findings | always              (--alert-on)
    min_confidence: medium       # low | medium | high            (--alert-min-confidence)
    detail: auto                 # summary | detail | auto        (--alert-detail)
  webhooks:
    - url: https://hooks.slack.com/services/T0/B0/AAA
      format: slack               # slack|teams|generic|discord|mattermost|googlechat

global:
  tls_mode: strict               # strict | lax | off             (--tls-mode)
  allow_internal_ips: false      # bool                           (--allow-internal-ips)
  endpoints: ["github=https://ghe.example.com/api/v3"]  # list    (--endpoint)

git:
  clone_dir: null                # path                           (--git-clone-dir)
  github_api_url: null           # URL, GHE / self-hosted GH      (--github-api-url)
  gitlab_api_url: null           # URL, self-hosted GitLab        (--gitlab-api-url)
```

Unknown fields are rejected (typo protection). `rules.enabled` only *replaces* the implicit `["all"]` default if you don't also pass `--rule` on the CLI — otherwise the two lists are additive, same as every other list field. `scan.only_valid: true` is a config alias for `validation_filter: active`; the two are mutually exclusive, same rule as the CLI flags.

### CI pattern

```yaml
# .github/workflows/secrets.yml — scan step
- name: Scan and alert
  env:
    # The webhook URL is a repository or organization Actions secret.
    SLACK_SECURITY_WEBHOOK: ${{ secrets.SLACK_SECURITY_WEBHOOK }}
  run: |
    kingfisher scan . --redact \
      --config ./kingfisher.yaml \
      --alert-webhook "$SLACK_SECURITY_WEBHOOK"
# kingfisher.yaml intentionally has no webhooks baked in (see the config
# init warning above) — this is how one gets added, from a CI secret, at
# scan time, with nothing credential-bearing in the committed file
```

For a one-off local run, the user passes the URL themselves, in their own terminal: `--alert-webhook "YOUR_SLACK_WEBHOOK_URL"`.

Full worked example, including alert routing, in [CI integration](#ci-integration) below.

---

## Scanning changes in CI (diff-focused)

Keep CI fast and still block new secrets by scanning only what changed, instead of the whole tree every run.

```bash
kingfisher scan . --redact \
  --since-commit origin/main \
  --branch "$CI_BRANCH"
```

- `--since-commit <ref>` diffs the branch tip against another ref and scans only what changed between them — the default fast path for a PR check.
- `--branch <ref>` (defaults to `HEAD`) names the ref being scanned; can point at an unchecked-out ref or even a bare Git URL.
- `--branch-root-commit <sha>` rewinds to that commit's parent and scans everything from there forward, regardless of whether files changed relative to another baseline — for resuming from a previous review point or a hotfix fork point, not for routine PR diffs.

```bash
# CI systems that expose base/head SHAs directly, scanning a Git URL with no local checkout
kingfisher scan https://github.com/org/repo.git --redact \
  --since-commit "$BASE_COMMIT" \
  --branch "$PR_HEAD_COMMIT"

# Resume from where a hotfix branch forked from main
kingfisher scan /path/to/repo --branch hotfix --redact \
  --branch-root-commit "$(git merge-base main hotfix)"
```

Exits `200` on any finding, `205` if any is validated-live — a CI job can fail automatically the moment a new credential slips in. See [Exit codes](#exit-codes).

---

## Platform-specific targets

Beyond a local path or Git URL, `scan` takes a provider subcommand. All of these need an auth token env var for private content; public content works without one.

**Every command in this section, and a scan of a Git URL, is for the user's own terminal.** `/platform-skills:kingfisher` confirms authorization, prints the command with `--redact`, names the variable it needs and afterwards asks for the redacted summary (counts by rule and by outcome, file paths). It never runs one of these scans, never sets, reads, echoes or checks the value of a `KF_*` variable or a cloud credential, and never asks the user to paste, export or show a token. Create the token on the provider's own token page, scoped read-only to what is being scanned. A Git URL is on this list even for a public repository, because Kingfisher uses the matching `KF_*` token for the clone when one is set.

| Platform | Subcommand | Auth env var | Example |
|---|---|---|---|
| GitHub org | `scan github --organization <org>` | `KF_GITHUB_TOKEN` | `kingfisher scan github --organization my-org --repo-clone-limit 500 --redact` |
| GitHub public events | `scan github --public-events` | `KF_GITHUB_TOKEN` (raises rate limit) | `kingfisher scan github --public-events --user alice --event-lookback-hours 12 --redact` |
| GitLab group | `scan gitlab --group <group>` | `KF_GITLAB_TOKEN` | `kingfisher scan gitlab --group my-group --redact` |
| Azure Repos org | `scan azure --azure-organization <org>` | `KF_AZURE_TOKEN` / `KF_AZURE_PAT` | `kingfisher scan azure --azure-organization my-org --redact` |
| Bitbucket workspace | `scan bitbucket --workspace <ws>` | `KF_BITBUCKET_TOKEN` (or `KF_BITBUCKET_OAUTH_TOKEN`) | `kingfisher scan bitbucket --workspace my-team --redact` |
| Gitea org | `scan gitea --organization <org>` | `KF_GITEA_TOKEN` | `kingfisher scan gitea --organization my-org --redact` |
| Hugging Face org | `scan huggingface --huggingface-organization <org>` | `KF_HUGGINGFACE_TOKEN` | `kingfisher scan huggingface --huggingface-organization my-org --redact` |
| S3 bucket | `scan s3 <bucket> [--prefix path/]` | `KF_AWS_KEY` + `KF_AWS_SECRET` (or `--profile`, or anonymous for public) | `kingfisher scan s3 my-bucket --prefix logs/ --redact` |
| GCS bucket | `scan gcs <bucket> [--prefix path/]` | `GOOGLE_APPLICATION_CREDENTIALS` or `--service-account` | `kingfisher scan gcs my-bucket --prefix data/ --redact` |
| Docker image | `scan docker <image>` or `scan docker --archive <tar>` | `KF_DOCKER_TOKEN` (else Docker keychain) | `kingfisher scan docker ghcr.io/org/image:latest --redact` |
| Jira issues | `scan jira --url <url> --jql "<query>"` | `KF_JIRA_TOKEN` (+ `KF_JIRA_USER` for Cloud) | `kingfisher scan jira --url https://jira.example.com --jql "project = SEC" --redact` |
| Confluence pages | `scan confluence --url <url> --cql "<query>"` | `KF_CONFLUENCE_TOKEN` (+ `KF_CONFLUENCE_USER` for Cloud) | `kingfisher scan confluence --url https://wiki.example.com --cql "label = secret" --redact` |
| Slack | `scan slack "<search query>"` | `KF_SLACK_TOKEN` | `kingfisher scan slack "api_key OR password" --redact` |
| Microsoft Teams | `scan teams "<search query>"` | `KF_TEAMS_TOKEN` (Graph API) | `kingfisher scan teams "password OR api_key" --redact` |
| Postman | `scan postman --all` (or `--workspace`, `--collection`) | `KF_POSTMAN_TOKEN` / `POSTMAN_API_KEY` | `kingfisher scan postman --all --redact` |

**Scanning Slack, Jira, Confluence, Teams, or Postman content is a compliance action, not just a technical one** — you are pulling private organizational communications and search results through a scanner. Confirm you're authorized to search that workspace/site before running any of these, the same caution as blast-radius mapping.

### GitHub Enterprise / self-hosted

Two separate flags matter, and they're not interchangeable:

- `--api-url <url>` on `scan github` — the **clone/enumeration** root (`https://ghe.example.com/api/v3/`).
- `--endpoint github=<url>` — the **validation** root, so PATs discovered in scanned source are checked against your GHE instance instead of `api.github.com`.

```bash
# Run in your own terminal, in a shell where KF_GITHUB_TOKEN is already set.
# Kingfisher reads KF_GITHUB_TOKEN itself; /platform-skills:kingfisher never sets, reads or prints it.
kingfisher scan github --redact \
  --organization my-org \
  --api-url https://ghe.corp.example.com/api/v3/ \
  --endpoint github=https://ghe.corp.example.com
```

They're usually the same host, but stay separate because some deployments front an SSO portal for repo access while token validation hits a direct API endpoint.

### Deprecated flags

`--github-user`, `--gitlab-group`, `--bitbucket-workspace`, `--slack-query`, `--jira-url`, `--confluence-url`, `--s3-bucket`, `--gcs-bucket`, `--docker-image`, and similar legacy top-level flags are deprecated. Use the `kingfisher scan <provider>` subcommand form shown above.

---

## Environment variables

| Variable | Purpose |
|---|---|
| `KF_GITHUB_TOKEN` | GitHub PAT |
| `KF_GITLAB_TOKEN` | GitLab PAT |
| `KF_GITEA_TOKEN` / `KF_GITEA_USERNAME` | Gitea PAT / private-clone username |
| `KF_AZURE_TOKEN` / `KF_AZURE_PAT` / `KF_AZURE_USERNAME` | Azure Repos PAT (username defaults to `pat`) |
| `KF_BITBUCKET_TOKEN` / `KF_BITBUCKET_USERNAME` / `KF_BITBUCKET_APP_PASSWORD` (deprecated 2025-09-09, disabled 2026-06-09) / `KF_BITBUCKET_OAUTH_TOKEN` | Bitbucket Cloud/Server auth |
| `KF_HUGGINGFACE_TOKEN` / `KF_HUGGINGFACE_USERNAME` | Hugging Face API + git auth |
| `KF_JIRA_TOKEN` / `KF_JIRA_USER` | Jira API token; user email required for Jira Cloud |
| `KF_CONFLUENCE_TOKEN` / `KF_CONFLUENCE_USER` | Confluence API token; user email required for Cloud |
| `KF_SLACK_TOKEN` | Slack API token |
| `KF_TEAMS_TOKEN` | Microsoft Graph API token |
| `KF_DOCKER_TOKEN` | Registry token (`user:pass` or bearer); falls back to Docker keychain |
| `KF_AWS_KEY`, `KF_AWS_SECRET`, `KF_AWS_SESSION_TOKEN` | S3 scanning credentials (session token optional) |
| `KF_RULE_CACHE_DIR` | Compiled rule cache location |

No token → public content still works everywhere it's publicly readable.

The user sets these in their own shell or CI secret store. `/platform-skills:kingfisher` names the one a command needs and does nothing else with it.

---

## Exit codes

| Code | Meaning |
|---|---|
| 0 | No findings |
| 200 | Findings discovered |
| 205 | Validated (live) findings discovered |

`kingfisher validate` and `kingfisher revoke` use a separate, simpler pair: `0` = at least one rule succeeded (valid / revoked), `1` = all failed or errored.

```bash
kingfisher scan . --since-commit origin/main --branch "$CI_BRANCH" --redact
rc=$?
case "$rc" in
  0)   echo "✅ no findings" ;;
  200) echo "⚠️  findings, none confirmed live" ;;
  205) echo "❌ live credential found"; exit 1 ;;
  *)   echo "❌ kingfisher failed (exit $rc)"; exit 1 ;;
esac
```

Decide up front whether CI should fail on `200` (any candidate) or only `205` (confirmed live). Failing only on `205` is materially more forgiving on day one of rollout — see [Rolling this out on a repo that has never run it](#rolling-this-out-on-a-repo-that-has-never-run-it).

---

## SSRF protection and TLS

Kingfisher blocks requests to internal/RFC1918/loopback addresses by default when validating discovered credentials or hitting configured endpoints — a scanner that fetches attacker-influenced URLs is itself an SSRF vector. Pass `--allow-internal-ips` to lift this, and only for endpoints you explicitly configured (self-hosted GHE, internal Artifactory, on-prem GitLab). `--tls-mode lax` relaxes certificate validation for the same category of internal self-hosted endpoints with non-public CAs; leave it `strict` for anything reaching the public internet.

---

## Alerting

`--alert-webhook <url>` (repeatable) sends findings to a chat/SIEM sink as they're discovered. Supported payload shapes: **Slack** (Block Kit), **Microsoft Teams** (MessageCard), **generic JSON**, **Discord** (Embed), **Mattermost** (Slack-compatible attachments), **Google Chat** (cardsV2) — set explicitly with `--alert-format`, or let Kingfisher infer it from the URL.

Key knobs: `--alert-on findings|always`, `--alert-min-confidence low|medium|high`, `--alert-detail summary|detail|auto`, `--alert-finding-filter all|exclude-inactive|only-active|access-map-only`, `--alert-include-secret` (off by default — opting in puts the literal secret value in the chat payload), `--alert-prevent-empty` (skip the sink when filters leave nothing to report). All of these have `kingfisher.yaml` `alerts:` equivalents (see [schema](#full-schema)), with per-webhook overrides taking precedence over `alerts.defaults`.

---

## Pre-commit and Husky

### `pre-commit` framework

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/mongodb/kingfisher
    rev: v2.13.0
    hooks:
      - id: kingfisher          # runs the kingfisher already on PATH (see Bootstrap)
        args: [scan, ., --staged, --quiet, --no-update-check, --redact]
```

`/platform-skills:kingfisher` shows this change and writes `.pre-commit-config.yaml` only after the user says yes. Turning the hook on is the user's step: they run `pre-commit install` in the repository themselves. pre-commit fetches the hook definition from the `mongodb/kingfisher` repository at the pinned `rev` when the hook is installed or first run, and each commit then runs the `kingfisher` binary already on `PATH` with the `args` above.

The full `args` list is required because `pre-commit` replaces the hook's default arguments. The configured hook runs `kingfisher scan . --staged --quiet --no-update-check --redact`: it snapshots the staged index into a temporary commit, diffs against `HEAD` (or an empty tree pre-first-commit), and scans only the staged delta. `--quiet` controls status/progress output; `--redact` masks finding values. Exit codes surface straight to `pre-commit`, so a `205` (live credential staged) fails the commit with no extra plumbing. Trigger it in CI without installing to `.git/hooks`:

```bash
# In your own terminal or CI.
pre-commit run kingfisher --all-files
```

Use the `kingfisher` hook: it runs the binary you installed at a pinned version. Upstream's other two hooks fetch code when the hook runs. `kingfisher-auto` downloads the binary on first use, `latest` unless `KINGFISHER_VERSION` is set, with no checksum check. `kingfisher-docker` runs `ghcr.io/mongodb/kingfisher:latest`.

[//]: # (full-plugin-only)

### Standalone hook (no `pre-commit` framework)

Copy the bundled hook relative to the loaded Kingfisher skill. Set `skill_dir` to the absolute directory containing that skill's `SKILL.md`: `skills/kingfisher` in a repository clone, the same path under the full plugin's root, or `platform-skills-kingfisher` in a portable installation. A plugin-directory edition ships no scripts, so `$skill_dir/scripts/pre-commit.sh` is missing there: set `PLATFORM_SKILLS_HOME` in the same command, as "Where the scripts come from" in the Kingfisher skill says, and the block copies `$PLATFORM_SKILLS_HOME/skills/kingfisher/scripts/pre-commit.sh` instead. Install the pinned scanner first (see Bootstrap).

```bash
skill_dir='<absolute directory containing the loaded Kingfisher SKILL.md>'
hook_src="$skill_dir/scripts/pre-commit.sh"
# A plugin-directory edition ships no scripts: use the platform-skills clone.
[ -f "$hook_src" ] || hook_src="${PLATFORM_SKILLS_HOME:-}/skills/kingfisher/scripts/pre-commit.sh"
# A configured hooksPath may be shared across repositories or managed by Husky.
# Use the framework integration above or below in that case.
if git config --get core.hooksPath >/dev/null; then
  echo 'Existing core.hooksPath: use its hook manager to add Kingfisher.' >&2
elif hooks_dir="$(git rev-parse --git-path hooks 2>/dev/null)"; then
  if [ -e "$hooks_dir/pre-commit" ] || [ -L "$hooks_dir/pre-commit" ]; then
    echo 'Existing pre-commit hook: integrate Kingfisher without replacing it.' >&2
  elif [ ! -f "$hook_src" ]; then
    echo 'Bundled hook not found: set PLATFORM_SKILLS_HOME to your platform-skills clone.' >&2
  elif mkdir -p "$hooks_dir"; then
    install -m 755 "$hook_src" "$hooks_dir/pre-commit"
  fi
else
  echo 'Run hook setup from a Git repository.' >&2
fi
```

This installs only in the current repository and skips installation with a message when a hook or configured `core.hooksPath` already exists. The setup block leaves shell options unchanged and returns control to an interactive shell after a guard. The installed hook runs the scanner on `PATH` and preserves its exit code; a missing scanner fails the commit. Nothing is downloaded during setup or at commit time. To undo, remove the hook you installed, after verifying it still matches the bundled file.

[//]: # (/full-plugin-only)

### Husky (Node.js)

These are the user's steps: `/platform-skills:kingfisher` prints the commands and does not run them. The user adds Husky as an exact-pinned dev dependency and runs its `init`, following Husky's get-started guide: https://typicode.github.io/husky/get-started.html. `init` creates `.husky/pre-commit` and adds a `prepare` script to `package.json`. The user then appends the scan to that hook:

```bash
# Run this yourself, in the repository.
# Runs the kingfisher already on PATH (see Bootstrap) with the flags upstream's
# own hooks use. Nothing is downloaded when the hook runs.
echo 'kingfisher scan . --staged --quiet --redact --no-update-check' >> .husky/pre-commit
```

Upstream's `scripts/install-husky.sh` writes the same line when run with no options. Don't pass `--auto-install` or `--use-docker`. `--auto-install` writes a hook that fetches a script from the upstream `main` branch and executes it on every commit, so each contributor runs whatever that branch holds. `--use-docker` runs the unpinned `latest` image.

**State the caveat when installing any of these:** these hooks run locally and cannot enforce anything on a contributor who bypasses local hooks or on a clone that skipped hook install — the CI gate (below) is the actual control; the hook is a fast, friendly first line.

---

## CI integration

**There is no official `mongodb/kingfisher-action`** (unlike, say, `zizmorcore/zizmor-action`). Run the scanner's container image, pinned by digest, and invoke it directly. Nothing is installed on the runner.

### Option A — hard-fail gate, digest-pinned container image

```yaml
# .github/workflows/secrets.yml
name: kingfisher

on:
  push:
    branches: [main]
  pull_request:

permissions: {}

jobs:
  kingfisher:
    name: Scan for leaked secrets
    runs-on: ubuntu-latest
    permissions:
      # Private repos only — public repos do not need this.
      contents: read
    steps:
      - name: Checkout
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1  # v7.0.1
        with:
          fetch-depth: 0           # kingfisher needs history for --since-commit
          persist-credentials: false

      - name: Scan PR diff for secrets
        env:
          # ghcr.io/mongodb/kingfisher:2.13.0, pinned by digest: a tag can be
          # moved to different content, a digest cannot.
          KINGFISHER_IMAGE: ghcr.io/mongodb/kingfisher@sha256:5c33018a13cf98176e1b00d35b8207940f7421a7d3313fbf1c533989d4bdadf9
          REPO_DIR: ${{ github.workspace }}   # the checked-out repository
          # Named env vars, resolved in shell — `${{ a || b }}` does not
          # evaluate `||` between two context lookups, it silently picks
          # empty string whenever `a` is unset.
          PR_BASE_SHA: ${{ github.event.pull_request.base.sha }}
          PUSH_BEFORE_SHA: ${{ github.event.before }}
        run: |
          set +e
          BASE_SHA="${PR_BASE_SHA:-$PUSH_BEFORE_SHA}"
          # On `push`, checkout has already moved the branch ref to this
          # commit, so comparing against it (or against `origin/main`, which
          # is the same commit on a direct push to main) diffs a commit
          # against itself and finds nothing. `github.event.before` is the
          # immutable pre-push SHA. A force-push or a branch's first push
          # reports an all-zero `before`, so fall back to the parent commit.
          if [ -z "$BASE_SHA" ] || [ "$BASE_SHA" = "0000000000000000000000000000000000000000" ]; then
            BASE_SHA="HEAD~1"
          fi
          docker run --rm -v "$REPO_DIR":/src "$KINGFISHER_IMAGE" scan /src \
            --since-commit "$BASE_SHA" \
            --branch "HEAD" \
            --redact
          rc=$?
          set -e
          case "$rc" in
            0)   echo "✅ no findings" ;;
            200) echo "⚠️  candidate findings, none confirmed live — not failing by default on a first rollout; see baseline/triage guidance below. Change this line to 'exit 1' for a stricter gate once a baseline absorbs the existing backlog" ;;
            205) echo "❌ live credential found in this diff"; exit 1 ;;
            *)   echo "❌ kingfisher failed (exit $rc)"; exit 1 ;;
          esac
```

`docker run` returns the container's exit code, so `200` and `205` reach the `case` unchanged. To move to a new release, read the digest behind its tag (`docker buildx imagetools inspect ghcr.io/mongodb/kingfisher:<version>` prints it as `Digest:`) and change the digest and the version comment together, in one commit, so the gate never changes behaviour on an upstream release by itself. Never pipe upstream's `install-kingfisher.sh` into `bash`: the job would run whatever that script and its downloads hold at the time.

### Option B — SARIF upload, findings as code-scanning alerts

```yaml
      - name: Scan and emit SARIF
        env:
          KINGFISHER_IMAGE: ghcr.io/mongodb/kingfisher@sha256:5c33018a13cf98176e1b00d35b8207940f7421a7d3313fbf1c533989d4bdadf9  # 2.13.0
          REPO_DIR: ${{ github.workspace }}   # the checked-out repository
        run: |
          docker run --rm -v "$REPO_DIR":/src "$KINGFISHER_IMAGE" \
            scan /src --format sarif --output /src/kingfisher.sarif --redact || true
          # kingfisher's exit code still reflects findings; `|| true` here because
          # this step's job is producing the SARIF, not gating — do the gating
          # in a separate step against the live exit code (Option A), not this one.

      - name: Upload SARIF
        uses: github/codeql-action/upload-sarif@819595899d1cfe1cc8699600736abce75d59edb3  # v4.39.6
        with:
          sarif_file: kingfisher.sarif
          category: kingfisher
```

Needs `security-events: write` on the job. As with any SARIF-only step, a green job here does **not** mean no secrets were found — it means they were filed as Security-tab alerts instead of failing the build. Pair with Option A's gating step if the check itself must go red.

### Option C — the kingfisher binary on the runner

Where a job cannot run containers, put a pinned release binary on the runner instead: download it and verify it as the official guide's "Pre-built Releases" and "Verifying Release Artifacts" sections show (https://github.com/mongodb/kingfisher/blob/main/docs/INSTALLATION.md), then run Option A's step with `kingfisher scan .` in place of the `docker run` line. Pin the release version and its verification together, in one commit, for the same reason as the digest above.

### Rolling this out on a repo that has never run it

Do not start by hard-failing on exit code `200` (any candidate). A first run against an established repo typically turns up a long tail of test fixtures, documentation examples, and intentionally-fake keys (`AKIAIOSFODNN7EXAMPLE` is AWS's own canonical example key and will match). Start advisory, or gate on `205` (confirmed-live) only, while you build the baseline:

```bash
kingfisher scan . --no-validate --redact \
  --confidence low \
  --manage-baseline \
  --baseline-file ./baseline-file.yml
```

Commit that baseline, then gate future PRs against it — new secrets fail, the existing backlog is tracked without blocking merges on day one. Burn the backlog down deliberately (validate each entry, rotate anything live, then remove it from the baseline), the same posture zizmor recommends for `unpinned-uses` on a repo that predates its default policy.

---

## Common mistakes

| Mistake | Consequence | Fix |
|---|---|---|
| Treating an `assumed` finding as confirmed-live | Ships a false sense of urgency, or the opposite — ignoring it | Check `finding.validation.outcome`; only `verified_active` is network-confirmed |
| Running `--blast-radius` or `revoke` against an account without authorization | Authenticated reconnaissance/destructive action against infrastructure you don't own the risk on | Confirm authorization before either flag, same as any pentest action |
| `revoke` without validating first | Kills a credential that may already be dead, or one still in active legitimate use | `validate` → confirm owner and rotation readiness → `revoke` |
| Comparing local scan counts to CI and calling it a regression | Remote clone = history only; local checkout = filesystem + history, so local often double-counts | Use `--git-history=none` locally to reproduce remote-style counts |
| Gating CI on exit code `200` from day one on an established repo | Every PR blocked by pre-existing fixtures and example keys | Baseline first, gate on `205` or start advisory |
| `:latest` Docker tag in a CI gate | Behavior changes silently on upstream release | Pin the digest behind a released version tag |
| Assuming `kingfisher.yaml` is auto-loaded | Config silently ignored, scan runs on defaults | Always pass `--config FILE` explicitly |
| Narrowing scan scope between baseline runs | `--manage-baseline` replaces a scanned repository's section with exactly what that run found — a narrower rule/path selection prunes entries that are still real | Use the same scope for baseline creation and later management |
| Building new automation on `kingfisher.*` rule IDs | Works today via the compatibility alias, breaks when the fallback is removed | Use `betterleaks.*` / `veles.*` IDs; run `kingfisher rules list` |
| Scanning Slack/Jira/Confluence without authorization to search that content | Compliance and access-scope violation, not just a technical one | Confirm authorization before any platform-target scan, same as blast-radius |

---

## Cross-references

- `/platform-skills:trivy` — fast, offline secret-pattern scanning bundled with CVE/license scans; hand off here when live validation, blast-radius, or platform-wide (Slack/Jira/S3/org) coverage is actually needed
- `/platform-skills:secrets` — how secrets are stored and rotated *inside* the cluster (ESO, Sealed Secrets); this reference is about secrets that already leaked, wherever they leaked to
- `/platform-skills:zizmor` — workflow-level `secrets:` context safety; complements, does not overlap with, literal leaked-credential detection
- `/platform-skills:supply-chain` — Cosign signing, SBOM, SLSA provenance for what the pipeline *produces*, not what leaked into it
- `/platform-skills:github-actions` — the CI workflow itself: OIDC, token scoping, job design
- `/platform-skills:preflight` — production-readiness sweep across mixed file types, including a secrets check
