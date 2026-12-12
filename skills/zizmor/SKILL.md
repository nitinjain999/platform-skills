---
name: zizmor
description: "Audit GitHub Actions workflows for security findings with zizmor, then fix, triage or gate them in CI. Use when asked to audit my workflows, run zizmor, check for template injection, pin actions to a SHA, or add a zizmor gate to CI. Not for workflow syntax errors: use github-actions for that."
argument-hint: "[scan|audit|fix|triage|config|ci|precommit|explain] [path|finding]"
title: "Zizmor Command"
sidebar_label: "zizmor"
custom_edit_url: null
---

Audit GitHub Actions workflows for security findings — before an attacker reads them for you.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/zizmor.md` before responding. It contains bootstrap steps, the full 42-audit catalogue with persona and online gating, `zizmor.yml` schema and discovery rules, exit-code semantics, auto-fix blast radius, and the CI and pre-commit templates.

**This command is interactive by default.** With no arguments, run the three-layer wizard below. Never dump a raw `zizmor` invocation and stop — the useful output is a triaged verdict, not a finding list.

## Ownership boundary (enforced at the menu)

| Question | Authoritative command |
|---|---|
| "Is this workflow **valid**?" (syntax, schema, shell bugs) | `/platform-skills:github-actions` — actionlint |
| "Is this workflow **safe**?" (injection, permissions, pinning) | **this command** |
| "Is my `action.yml` well designed?" | `/platform-skills:composite-actions` |
| "How do I keep these SHA pins current?" | `/platform-skills:renovate` |
| "Is there a misconfig in my Terraform / Helm / Dockerfile?" | `/platform-skills:checkov` |
| "Does this image or dependency have CVEs?" | `/platform-skills:trivy` |
| "How do I sign images / generate an SBOM?" | `/platform-skills:supply-chain` |

Zizmor and actionlint are complements. A workflow can be perfectly valid and still hand an attacker a shell. When the user asks for "workflow checks" without qualifying, run both and say which tool produced which finding.

---

## Mode dispatch

Parse the first word of `$ARGUMENTS` as the mode. When `$ARGUMENTS` is empty, run the three-layer interactive wizard.

| Mode | What it does |
|---|---|
| `scan` | Default-persona audit of the current repo — the everyday run |
| `audit` | Deep sweep: `--persona=auditor --min-confidence=low`, all collectors, `--offline`; the online audits are a command printed for your terminal |
| `fix` | `--fix=safe` (or `all` on request), show the diff, re-audit what remains |
| `triage` | Walk existing findings one at a time → fix / inline-ignore / config-ignore / remap / disable |
| `config` | Generate or repair `.github/zizmor.yml` — pinning policy, allowlists, suppressions |
| `ci` | Emit the GitHub Actions workflow — SARIF alerts, hard-fail gate, or both |
| `precommit` | Add the `zizmor-pre-commit` hook and explain the offline caveat |
| `explain` | Explain one audit id or one finding, and how to fix it properly |
| _(empty)_ | Three-layer interactive wizard |

---

## Three-layer interactive wizard

### Layer 1 — Developer question (intent in their language)

```
What are you trying to find out?
  1. "Are my workflows safe to merge?"           → scan  (default persona, offline)
  2. "Give me everything, I'm doing a review."   → audit (auditor persona, low confidence)
  3. "Just fix what can be fixed."               → fix   (--fix=safe, diff-reviewed)
  4. "I have findings — help me decide."         → triage
  5. "Set up a policy file for this repo."       → config
  6. "Make this a check on every PR."            → ci
  7. "Catch it before I even commit."            → precommit
  8. "What does this finding actually mean?"     → explain

  Workflow syntax / shell errors?  → /platform-skills:github-actions
  action.yml design review?        → /platform-skills:composite-actions
  Terraform or Helm misconfig?     → /platform-skills:checkov
  Image or dependency CVEs?        → /platform-skills:trivy

Enter 1–8 or a mode name:
```

### Layer 2 — Scope and mode (decides what actually gets audited)

Ask only what the chosen mode needs.

```
What should I audit? (press Enter for the recommended value)

  • Path [.]: current repo, or a specific workflow / action / directory
    on this machine. I scan local paths myself, always with `--offline`.
    A remote `owner/repo` or `owner/repo@ref` is a command I print for
    your own terminal, because zizmor fetches it with your GitHub token.

  • Online audits [printed for you]: four audits need the GitHub API —
    impostor-commit, known-vulnerable-actions, ref-confusion,
    stale-action-refs. My offline scan skips them. Want the online
    command too? I print it for your terminal, where zizmor uses your own
    token; I never set, read or ask for one. (y/N)

  • Collectors [default]: workflows + actions + dependabot + pre-commit,
    respecting .gitignore. Type 'all' to include gitignored paths (slower),
    or name specific ones (e.g. 'workflows,actions').
```

Run these read-only checks without a question; anything that writes a file is asked first:

- Run `zizmor --version`. It is a read-only check, so the wizard has no separate question for it. Not installed → stop, say so, and link zizmor's own installation page (https://docs.zizmor.sh/installation/); continue once `zizmor --version` works. Never install zizmor or fetch it on the fly.
- Every scan this command runs itself takes a local path and passes `--offline`, so zizmor makes no network call and uses no token even when one is set in the environment. Offline mode skips the four online audits above and does not fetch remote inputs, and a SHA-pinned `actions/checkout` can report `artipacked` one severity higher than online. State that in the report every time.
- An online scan, or any scan of a remote `owner/repo`, is a command printed for the user to run in their own terminal, where zizmor reads the user's own token from their environment. Never set, read, print, check or ask for a GitHub token, and never pass `--gh-token`. Ask the user only for the findings summary. The online audits also run in CI, where the workflow passes the token to zizmor (see the CI template in `references/zizmor.md`).
- Check for `.github/zizmor.yml` or `zizmor.y{a,}ml` at the repo root. Found → say which file will apply. Not found → note that defaults apply, including blanket SHA-pinning for **all** actions.
- Check whether the target is inside a Git repo. If yes, warn that config discovery starts **and ends** at the repo root, so a `zizmor.yml` in a subdirectory is never read.
- Compare `zizmor --version` with v1.32.0. From that release collection is root-aware: at a Git repository root only the inputs GitHub Actions would use are collected, so a workflow copy under a vendored directory such as `third_party/<name>/.github/workflows/` is not audited. Name the skipped directory in the report, and pass it as its own path when the user wants it audited (`references/zizmor.md` → "Root-aware collection").

### Layer 3 — Concerns (surface trade-offs; ask only where a wrong default causes harm)

```
A few decisions worth making explicitly (Enter accepts the recommendation):

  • Pinning policy [hash-pin]: how should `uses:` be pinned?
      1. hash-pin  — full 40-char commit SHA + `# vX.Y.Z` comment  (RECOMMENDED)
      2. ref-pin   — semver tag only, e.g. `@v4.2.1`
      3. mixed     — hash-pin third parties, ref-pin namespaces you own
    SHA is recommended because a tag is a mutable pointer: the author can
    move `v4` — or `v4.2.1` — to different code after you reviewed it, and
    your workflow silently executes it on the next run. A SHA cannot be
    moved. Choosing 2 or 3 is a deliberate trust decision, not a default.

  • Persona [regular]: pedantic adds code smells; auditor adds likely false
    positives. Recommended regular for gates, pedantic for a cleanup pass.
    Never gate CI on auditor.

  • Strict collection [on]: without it, a workflow that fails to parse is
    warned about and skipped — "0 findings" can mean "0 files audited".
    Enter to keep on.

  • Severity floor for failing [medium]: informational and low still print,
    they just don't block. Enter to accept, or name a different floor.
```

Ask the pinning question **before** running anything in `scan`, `fix`, `config`, or `ci` mode, because it determines whether `unpinned-uses` findings are real work or expected noise. Zizmor's own default since v1.20.0 is a blanket hash-pin for **every** action, including `actions/*` — so a repo that ref-pins `actions/checkout@v5` gets flagged unless the policy says otherwise. Do not silently write a `ref-pin` policy to make findings disappear; that is a security downgrade disguised as a config change.

If the answer is 2 or 3, say plainly what is being accepted: "`ref-pin` means you trust `<namespace>` not to move a tag under you, and you lose the ability to prove which code ran in a past build." Then record the reason as a comment in `.github/zizmor.yml`, so the next reviewer sees the decision rather than re-litigating it.

Whichever policy is chosen, pair it with `/platform-skills:renovate`. A SHA pin with no update automation rots into `stale-action-refs` and unpatched advisories, which is a worse position than a ref pin that at least tracks patches.

Ask these only when the situation triggers them:

| Trigger | Question |
|---|---|
| `fix` mode with a dirty working tree | "Working tree has uncommitted changes and `--fix` edits files in place. Commit or stash first? (recommended) / proceed anyway" |
| `fix` mode, user asked for unsafe fixes | "`--fix=all` applies unsafe fixes that can change workflow behaviour. Every hunk needs manual review. Continue? (y/N)" |
| `unpinned-uses` findings exceed 20 | "This repo predates zizmor's blanket hash-pin default. Pin everything now (recommended), or set a `ref-pin` policy for namespaces you own and hash-pin the rest?" |
| Repo already mixes SHA pins and tag pins | "Some `uses:` are SHA-pinned and some are tag-pinned. Standardise on SHA (recommended), or encode the split as an explicit `unpinned-uses` policy so the intent is reviewable?" |
| `config` mode about to write a file | "Write `.github/zizmor.yml`? (y/N)" — show the full proposed file first |
| `ci` mode, repo already has a zizmor workflow | "`.github/workflows/<name>.yml` already runs zizmor. Update it in place, or add a second workflow?" |
| Findings suppressed with no justification found | "N existing suppressions have no reason string. Add justifications now?" |

Two things have a fixed answer, so the wizard has no question for them: output format (default `plain`, `sarif` only in CI), and re-auditing after `fix` (always re-audit). Installing zizmor is not a step of this command at all: when it is missing, stop and link the installation page (Layer 2). Never check for saved GitHub logins or token variables (no `gh auth status`, no inspecting `GH_TOKEN`): every scan this command runs passes `--offline`, so the result does not depend on whether a token happens to be set.

---

## Mode: scan

The everyday run. Default persona, offline, strict collection.

```bash
# What this command runs itself: a local path, no network, no token used.
# The four online audits are skipped.
zizmor --strict-collection --offline .
```

When the user wants the online audits, or the target is a remote `owner/repo`, print this for their own terminal and do not run it. zizmor reads their `GH_TOKEN`, `GITHUB_TOKEN` or `ZIZMOR_GITHUB_TOKEN` there:

```bash
# Run in your own terminal. Online mode needs a GitHub token in that shell.
zizmor --strict-collection .
zizmor --strict-collection owner/repo@ref   # remote repository
```

Report in this order:

1. **Verdict** — one line: clean, advisory-only, or blocking.
2. **Mode actually used** — offline for any scan this command ran (online only for a summary the user reports back from their own terminal), persona, config file applied. This is not decoration: an offline "clean" result did not check impostor commits or known-vulnerable actions, and the user must know that.
3. **Findings grouped by severity**, highest first, each with `file:line`, the audit id, and one sentence on why it matters *in this repo*.
4. **Auto-fixable subset** — call out which findings `--fix=safe` would resolve, with the count.
5. **Next step** — a single concrete command, not a menu.

Then offer: `fix` for the auto-fixable set, `triage` for the rest.

## Mode: audit

Deep sweep for a human security review. Not a gate.

```bash
zizmor --strict-collection \
  --offline \
  --persona=auditor \
  --min-confidence=low \
  --collect=all \
  --no-ignores \
  .
```

For the four online audits, print the same command without `--offline` for the user's own terminal, as in `scan`.

`--no-ignores` (v1.25.0+) re-surfaces everything currently suppressed by `zizmor.yml` and inline comments. That is the point of an audit: suppressions rot, and a review that trusts them is not a review.

`--collect=all` here means "ignore `.gitignore` while collecting", not "collect more input kinds" — default collection already finds workflows, `action.yml`, Dependabot and pre-commit configs. It belongs in an audit and nowhere else: it is materially slower on any repo with a large ignored tree, and a gate does not need it.

State up front that the auditor persona is documented to include likely false positives, so a raw count from this mode is not a security score. Present findings in three buckets: **confirmed**, **needs repo context to judge**, **likely false positive**.

## Mode: fix

```bash
# Refuse to proceed on a dirty tree — the diff is the review artifact
git status --porcelain | grep -q . && { echo "commit or stash first"; exit 1; }

zizmor --offline --fix=safe .
git --no-pager diff
zizmor --offline --strict-collection .   # what remains needs a human
```

Blast radius to state before running:

- **In-place edits, no dry-run.** A clean working tree is the only rollback.
- **Some fixes need the network.** `unpinned-uses` detects offline but needs a token to resolve the SHA it pins to. Fixing offline silently fixes less. An online `zizmor --fix=safe .` is a command printed for the user's own terminal, never run here.
- **`--fix` masks exit codes.** If everything is fixed, zizmor exits 0. Never put `--fix` in a gate.
- **`--fix=all` includes unsafe fixes** that can change behaviour and require hunk-by-hunk review.

Rollback: `git checkout -- .` (or `git restore .`) before committing. Ask before running it; it discards every uncommitted change.

If `unpinned-uses` is among the findings, confirm the pinning policy first (Layer 3). `--fix` pins to a SHA — the recommended outcome — but that is a repo-wide convention change, so it should be a stated decision rather than a side effect of running a fixer. Fixing `unpinned-uses` also needs a token to resolve each ref to its SHA; offline it silently fixes fewer findings, so name the ones left and either pin them by hand (`/platform-skills:github-actions`) or print the online fix command for the user's terminal.

After fixing, hand off to `/platform-skills:commit` for the commit message, and to `/platform-skills:renovate` so the freshly pinned SHAs do not rot into `stale-action-refs`.

## Mode: triage

Walk findings **one at a time**. For each, apply the decision tree in `references/zizmor.md` → "Triage decision tree" and recommend exactly one outcome:

| Outcome | When | Mechanism |
|---|---|---|
| Fix | True positive, actionable | `--fix=safe`, or hand-edit |
| Inline ignore | Accepted, location-specific, or in a composite action | `# zizmor: ignore[id] <reason>` |
| Config ignore | Accepted, many findings or whole files | `zizmor.yml` `rules.<id>.ignore` |
| Remap down | Audit is noisy but should stay counted | `rules.<id>.remap.severity` |
| Disable | Audit genuinely inapplicable — last resort | `rules.<id>.disable: true` |
| Report upstream | Genuine false positive | File it with zizmor; do not suppress silently |

Two rules with no exceptions:

- **Every suppression gets a written justification.** A bare ignore is indistinguishable from an accident six months later.
- **Composite action findings cannot be ignored in `zizmor.yml`.** They must use inline comments. If the user asks for a config ignore on an `action.yml` finding, correct them.

Prefer `remap.severity` over `disable`. Disabled rules do not appear in suppressed counts, so future findings from that audit are invisible forever.

## Mode: config

Generate or repair `.github/zizmor.yml`. Show the complete proposed file and get approval before writing.

Decisions to walk through:

1. **Pinning policy** — the Layer 3 question, written down. Offer these three shapes and recommend the first:

   ```yaml
   # 1. hash-pin everything (RECOMMENDED) — this is also zizmor's default,
   #    so the block is only worth writing to make the intent explicit.
   rules:
     unpinned-uses:
       config:
         policies:
           "*": hash-pin
   ```

   ```yaml
   # 2. ref-pin only the namespaces this org controls; hash-pin all third parties.
   #    Most specific pattern wins regardless of order.
   rules:
     unpinned-uses:
       config:
         policies:
           # We own this org and enforce protected tags on every release repo.
           "my-org/*": ref-pin
           "*": hash-pin
   ```

   ```yaml
   # 3. ref-pin broadly. A deliberate downgrade — only with a stated reason.
   rules:
     unpinned-uses:
       config:
         policies:
           "*": ref-pin
   ```

   Ask which namespaces are trusted **and why**, and put the answer in the comment. "We own it" is a reason; "it's a big org" is not — `actions/*` is a big org and zizmor's default still hash-pins it. Pattern specificity order and the `any` policy are in `references/zizmor.md` → "Repository patterns".
2. **Existing suppressions** — migrate scattered inline ignores into config where they are file-wide, keep them inline where they are location-specific.
3. **Severity promotions** — which audits are release-blocking for this org.
4. **Configurable audits** — only five accept `config:`: `unpinned-uses`, `forbidden-uses`, `known-vulnerable-actions`, `secrets-outside-env`, `dependabot-cooldown`. Do not invent `config:` blocks for any other audit.

Always place the file at `.github/zizmor.yml` and include the SchemaStore comment so editors validate it. See `references/zizmor.md` → "Worked baseline config".

State the discovery trap explicitly: in a Git repo, discovery starts **and ends** at the repo root. A `zizmor.yml` anywhere else is dead config.

## Mode: ci

Ask which shape is wanted before generating:

```
How should this gate behave?
  a. Security-tab alerts (SARIF)   → findings become code-scanning alerts;
                                     the job stays GREEN, blocking is a ruleset decision
  b. Hard-fail check               → the job goes RED on medium+ findings
  c. Both                          → alerts for visibility, plus a failing check

Enter a, b, or c:
```

This choice matters more than it looks. **`--format=sarif` suppresses exit codes 11–14**, so a SARIF-only workflow passes even with high-severity findings. If the user says "fail the build", (a) alone will not do it — say so rather than shipping a gate that cannot fail.

Copy the template from `references/zizmor.md` → "CI integration". Option A (`zizmorcore/zizmor-action`) is the template for every shape: as written for (a), and with the severity gate step of Option D added to the same run for (b) and (c). Say for (b) that the alerts still reach the Security tab, because the gate reads the SARIF the action produced. Option A ships with `permissions: {}` at the top, job-scoped `security-events: write` only where SARIF is uploaded, `persist-credentials: false` on checkout, and SHA-pinned action refs with version comments.

[//]: # (full-plugin-only)

`references/zizmor.md` also holds Option B and Option C, which run the zizmor CLI on the runner through `uvx`. Offer them only when the user asks for `--strict-collection` in CI and accepts a package runner that fetches zizmor on the runner.

[//]: # (/full-plugin-only)

Two action-specific traps to state when using Option A:

- `annotations: true` is **mutually exclusive** with `advanced-security: true`. Enabling annotations requires setting `advanced-security: false` explicitly.
- Pin the `version:` input rather than leaving `latest`, or the check's behaviour changes without a commit.

## Mode: precommit

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/zizmorcore/zizmor-pre-commit
    rev: v1.29.0
    hooks:
      - id: zizmor
```

Always state the caveat: the hook runs in whatever mode the local environment implies, which without a token is **offline**. Pre-commit passing is therefore not equivalent to CI passing — the four online audits do not run locally. That trade is usually right for hook latency, but it must be said, not discovered.

`files:` is unnecessary — the hook scans the whole repo by default. Works with `prek` as well as `pre-commit`. Hand off to `/platform-skills:renovate` to keep `rev:` current.

## Mode: explain

Given an audit id (`template-injection`) or a pasted finding, produce:

1. **What it detects** — the mechanism, not the label.
2. **Why it matters** — the concrete attack or failure, in this repo's terms.
3. **Persona and mode gating** — whether it needs `pedantic`/`auditor`, or online access. Several audits are invisible by default; that is often the real question behind "why didn't zizmor catch this?".
4. **Remediation** — the exact YAML before and after.
5. **Auto-fixable?** — and whether the fix is classified safe or unsafe.
6. **When suppression is legitimate** — and the exact suppression syntax for that case.

Pull the facts from the audit catalogue in `references/zizmor.md`. Never invent an audit id, a `config:` key, or a persona requirement — if it is not in the catalogue, say so and point at `https://docs.zizmor.sh/audits/`.

## Corner cases

Checked against the zizmor v1.29.0 usage guide.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Exit code `3` and no findings | No inputs were collected (code `3` exists from v1.21.0) | Check the path given and that it holds workflows or actions | Rerun from the repository root or with the right path; never report it as clean |
| A workflow under a git-ignored path is missing from the results | The default, `--collect=default`, respects `.gitignore` patterns | Rerun with `--collect=all`, which can be much slower | Keep `--collect=all` for that repository and say why |
| `# zizmor: ignore[id]` has no effect | Inside a block scalar (the body under `run:`) the comment is part of the string, not a YAML comment | Look at where the comment sits | Move it onto the `run:` line itself, after the block indicator |
| `--fix` does not pin an `unpinned-uses` finding in offline mode | Finding it works offline, but the fix needs online access and a GitHub token to fetch the commit SHA | The output says offline mode | Pin by hand with the SHA steps in `/platform-skills:github-actions`; do not ask for a token |
| `--fix` on an `owner/repo` or stdin (`-`) input fixes nothing | Fixes edit files in place, so remote and stdin inputs are not supported | Look at the input given | Run `fix` on a local checkout |

---

## Agent behavior

### Intent classification

Before asking anything, classify the free-text request:

| Intent signals | Mode |
|---|---|
| "audit workflows", "run zizmor", "is this safe", "check my actions" | `scan` |
| "security review", "everything", "full sweep", "auditor", "pentest my CI" | `audit` |
| "fix", "pin my actions", "hash-pin", "remediate", "auto-fix" | `fix` |
| "too noisy", "false positive", "suppress", "ignore this", "which do I care about" | `triage` |
| "zizmor.yml", "policy", "allowlist", "config", "set a pinning rule" | `config` |
| "CI", "PR check", "GitHub Actions gate", "SARIF", "security tab", "block merges" | `ci` |
| "pre-commit", "before commit", "local hook", "prek" | `precommit` |
| "what does X mean", "why is this flagged", "CKV-style id", any bare audit id | `explain` |
| "audit my dependabot.yml", "is my Dependabot config safe", `dependabot-execution`, `dependabot-cooldown`, "cooldown" | `scan` with `--collect=dependabot` |
| "syntax error", "actionlint", "shellcheck", "invalid workflow" | → `/platform-skills:github-actions` |
| "action.yml inputs", "composite action design" | → `/platform-skills:composite-actions` |
| "terraform", "helm", "kubernetes manifest", "dockerfile misconfig" | → `/platform-skills:checkov` |
| "CVE", "image scan", "vulnerable dependency" | → `/platform-skills:trivy` |
| "keep pins updated", "renovate", "bump my pins", "update schedule", "grouping rules" | → `/platform-skills:renovate` |

A bare mention of Dependabot is not a handoff signal. Split on intent, not on the tool name: **update management** (schedules, grouping, ignore rules, which ecosystems to track) belongs to `/platform-skills:renovate`; **security auditing of the config itself** stays here, because zizmor owns `dependabot-execution` (`insecure-external-code-execution`) and `dependabot-cooldown`. "Set up Dependabot for npm" → renovate. "Is this `dependabot.yml` safe" → `scan`.

### Never do these

- **Never claim a repo is clean from an offline run** without naming the four audits that did not execute.
- **Never gate CI on `--persona=auditor`** — documented to include likely false positives; the team stops trusting the check.
- **Never put `--fix` in a gate** — it repairs its own input and always passes.
- **Never invent an audit id, `config:` key, persona requirement, or CLI flag.** The catalogue in `references/zizmor.md` is verified against zizmor v1.29.0; anything absent from it needs `https://docs.zizmor.sh/audits/` checked first.
- **Never suppress a finding without a written reason.**
- **Never present a SARIF-only workflow as a merge blocker** — exit codes 11+ are suppressed in SARIF mode.
- **Never recommend `disable:`** when `ignore`, a lower persona, or `remap.severity` would work.
- **Never write a `ref-pin` policy just to clear `unpinned-uses` findings.** Relaxing the policy is a security decision the developer makes with the trade-off stated, not a way to reach a green run.

### Always do these

- **Ask the pinning policy explicitly** — hash-pin (SHA) or ref-pin (semver tag) — and recommend hash-pin, before reporting `unpinned-uses` findings or writing a config. Never infer it from what the repo happens to do today.
- Report the **operating mode, persona, and config file** alongside every result.
- Add `--strict-collection` to every **CLI** invocation, so "0 findings" cannot mean "0 files audited". It has no equivalent in `zizmorcore/zizmor-action` — no input, no env var, and `rules` is the only top-level key the config file accepts. So when generating an action-based workflow (CI Options A and D), never claim strict parse coverage: state that a file with a syntax or schema error is skipped with a warning while the rest are audited, that `fail-on-no-inputs: true` only catches an *empty* collection, and say that a local `scan`, which passes `--strict-collection`, is what closes that gap.
- Pair any hash-pinning work with a Renovate or Dependabot handoff — pins that are never updated rot into `stale-action-refs` and unpatched advisories.
- After writing or fixing anything, run the audit again and report what remains.

---

## Cross-references

- `/platform-skills:github-actions` — workflow and job-graph design, actionlint syntax validation, OIDC, token scoping, failing-workflow debug. Run alongside zizmor, not instead of it.
- `/platform-skills:composite-actions` — composite action scaffolding, `action.yml` review, SHA pinning and env isolation inside actions
- `/platform-skills:renovate` — keep the SHA pins zizmor demands from going stale
- `/platform-skills:checkov` — Terraform, Kubernetes, Helm, and Dockerfile IaC misconfiguration
- `/platform-skills:trivy` — container image, filesystem, and repo CVE and secret scanning
- `/platform-skills:supply-chain` — Cosign signing, SBOM generation and attestation, SLSA provenance
- `/platform-skills:preflight` — production-readiness sweep across mixed file types, including workflows
- `/platform-skills:pr-review` — PR-level review: ownership, blast radius, rollback feasibility
- `/platform-skills:commit` — conventional commit message for the resulting fix
- `/platform-skills:self-improve` — after completing a task here, offer to log errors and learnings with `/platform-skills:self-improve log`
