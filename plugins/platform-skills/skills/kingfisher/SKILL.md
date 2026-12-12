---
name: kingfisher
description: "Find leaked secrets with Kingfisher, show which are still live and guide revoking them. Use when asked to scan for secrets, did we leak a key, is this token still live, what can it reach, revoke this token, or block new secrets in CI. Not for storing secrets in a cluster: use secrets for that."
argument-hint: "[scan|audit|validate|revoke|baseline|triage|config|ci|precommit|explain] [target|finding]"
title: "Kingfisher Command"
sidebar_label: "kingfisher"
custom_edit_url: null
---

Find a leaked secret, prove whether it's still alive, see what it can reach, and kill it — in that order.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/kingfisher.md` before responding. It contains bootstrap steps, the full CLI surface (scan, validate, revoke, baseline, config), the `kingfisher.yaml` schema, platform-target commands with their auth env vars, exit-code semantics, CI templates, and the pre-commit/Husky setup.

[//]: # (full-plugin-only)

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

The one script here is the bundled hook `scripts/pre-commit.sh`, relative to this `SKILL.md`, which the standalone setup in `references/kingfisher.md` → Standalone hook copies. Set `skill_dir` to the absolute directory containing this loaded skill before that setup. In a repository clone that is `skills/kingfisher`; the full plugin carries the script beside this file too, and a portable install carries it inside `platform-skills-kingfisher/scripts/`. Only when `$skill_dir/scripts/pre-commit.sh` does not exist (a plugin-directory edition) set `$PLATFORM_SKILLS_HOME` as above; the setup then copies `$PLATFORM_SKILLS_HOME/skills/kingfisher/scripts/pre-commit.sh`. Set both in the same command as the setup block, because shell variables do not carry over between Bash commands.

[//]: # (/full-plugin-only)

**This command is interactive by default.** With no arguments, run the three-layer wizard below. Never dump a raw `kingfisher scan` invocation and stop — the useful output is a triaged verdict, not a wall of candidate strings.

## Ownership boundary (enforced at the menu)

| Question | Authoritative command |
|---|---|
| "Is there a hardcoded-looking secret in this repo?" (fast, offline, bundled with a CVE scan) | `/platform-skills:trivy` `secrets` mode |
| "Is that secret still **live**? What can it reach? Kill it." | **this command** |
| "Did a secret leak into Slack, Jira, Confluence, S3, or a whole GitHub org — not just one repo?" | **this command** |
| "How should secrets be stored/rotated *inside* my cluster?" | `/platform-skills:secrets` |
| "Is my workflow's `secrets:` context usage safe?" | `/platform-skills:zizmor` |
| "Is there a CVE in my image or dependencies?" | `/platform-skills:trivy` |
| "How do I sign images / generate an SBOM?" | `/platform-skills:supply-chain` |

Trivy's `secrets` scanner and Kingfisher are not the same depth of tool: Trivy tells you a string *matches a pattern*, offline, as part of a broader vuln/license scan. Kingfisher live-validates the candidate against the real provider, tells you if it's actually dangerous, and can map or kill it. Run both if you want a cheap first pass and a specialist second pass — they are not redundant.

---

## Mode dispatch

Parse the first word of `$ARGUMENTS` as the mode. When `$ARGUMENTS` is empty, run the three-layer interactive wizard.

| Mode | What it does |
|---|---|
| `scan` | Default run on a local path or checkout, offline (`--no-validate`): the everyday check. Live validation, and any scan of a remote or platform target, is a command the user runs |
| `audit` | Deep sweep of a local path or checkout for a security review: low confidence, full history, offline. Live validation, blast radius and any remote or platform target are commands the user runs |
| `validate` | Check whether one known secret string is still live — no scan; the user runs the command, the secret stays out of the conversation |
| `revoke` | Kill one known secret directly through its provider — destructive, confirm first; the user runs the command |
| `baseline` | Create or update a baseline so future scans report only new secrets |
| `triage` | Walk existing findings one at a time → validate / revoke / rotate / accept-in-baseline / false-positive |
| `config` | Generate or repair `kingfisher.yaml` |
| `ci` | Emit a CI gate: hard-fail, SARIF alerts, or both, from a digest-pinned image or a runner binary |
| `precommit` | Show the `.pre-commit-config.yaml` change for the `kingfisher` hook (or the Husky line), write the file only after a yes, print the install command for the user to run, and state the caveat |
| `explain` | Explain a rule id, an exit code, or a validation outcome |
| _(empty)_ | Three-layer interactive wizard |

---

## Three-layer interactive wizard

### Layer 1 — Developer question (intent in their language)

```
What are you trying to find out?
  1. "Did we commit a secret? Check my repo."        → scan
  2. "Full sweep — I'm doing a security review."      → audit
  3. "I have a key from somewhere — is it still live?" → validate
  4. "Kill this credential now."                       → revoke
  5. "Only show me new secrets, not the old backlog."  → baseline
  6. "I have findings — help me decide what to do."    → triage
  7. "Set up a kingfisher.yaml for this repo."         → config
  8. "Make this a check on every PR."                  → ci
  9. "Catch it before I even commit."                  → precommit
  10. "What does this finding/exit code mean?"          → explain

  Pattern-only secret scan bundled with a CVE pass? → /platform-skills:trivy
  Workflow secrets: context usage?                  → /platform-skills:zizmor
  Storing/rotating secrets inside the cluster?       → /platform-skills:secrets

  For 3 and 4, do not paste the key or token here. I give you the command
  with a placeholder and you run it in your own terminal.

Enter 1–10 or a mode name:
```

### Layer 2 — Scope and target (decides what actually gets scanned, and how invasively)

Ask only what the chosen mode needs.

```
What should I scan? (press Enter for the recommended value)

  • Target [.]: a local path or a local Git checkout is what I scan
    myself. Anything remote is a command I print for your own terminal:
    a Git URL, or a platform target (github/gitlab/bitbucket/gitea/azure/
    huggingface org or user, s3/gcs bucket, docker image, jira/confluence/
    slack/teams/postman search). Those sign in with your token, so I name
    the variable the command needs (KF_GITHUB_TOKEN, etc.), never ask for
    its value, and work from the redacted summary you report back.
    See references/kingfisher.md → Platform-specific targets.

  • History [working tree + history]: local paths scan both by default,
    which double-counts anything still present in a tracked file (once from
    the file, once from the commit it entered on). `--git-history=none`
    scans the working tree only; a remote URL target is history-only by
    default (bare clone).

  • Live validation [off in every scan I run]: I pass `--no-validate`, so
    my scan is static and sends nothing to a provider: you get "looks like
    a key," not "is a key." To learn which candidates still authenticate,
    I print the same scan without that flag for you to run in your own
    terminal.
```

**Before printing a command for a platform target or a Slack/Jira/Confluence/Teams/Postman search, and before printing a live-validation or `--blast-radius` command, confirm authorization out loud.** These are not passive reads: platform-target scans pull private organizational content with the user's token, live validation sends each candidate to its provider, and blast-radius mapping authenticates *as the discovered credential* against a live provider. State plainly that you're only proceeding because the user confirmed access is authorized. None of these is ever run from this conversation: print the command, with `--redact`, for the user's own terminal.

**A remote target is never scanned from this conversation.** The scans this command runs itself take a local path or a local Git checkout, always with `--no-validate --redact`. Everything that reaches a remote system is a command printed for the user's own terminal after the authorization question: a GitHub, GitLab, Bitbucket, Gitea, Azure Repos or Hugging Face org, user or repository over the API; Slack, Jira, Confluence, Teams or Postman; an S3 or GCS bucket; a registry image; and a Git URL. Name the variable the command needs to find set in that shell (`references/kingfisher.md` → Platform-specific targets lists them) and point the user to the provider's own documentation for creating a narrowly scoped, read-only token. Never ask the user to paste, export or show a token, and never set, read, echo or check the value of a `KF_*` variable or a cloud credential yourself. When the user has run the command, ask only for the redacted summary: counts by rule and by outcome, and file paths. Never ask for a secret value.

A Git URL is handled the same way even when the repository is public, because Kingfisher uses `KF_GITHUB_TOKEN` (or the matching variable for another host) for the clone when it is set, and this command does not look at that variable. To have this command scan a public repository itself, the user clones it and gives the path of the checkout.

Run these read-only checks without a question; anything that writes a file is asked first:

- Run `kingfisher --version`. It is a read-only check, so the wizard has no separate question for it. Not installed → point the user to the official installation guide (https://github.com/mongodb/kingfisher/blob/main/docs/INSTALLATION.md) and the pinning notes in `references/kingfisher.md` → Bootstrap, and continue once `kingfisher --version` works.
- Check for `kingfisher.yaml` at the target root. **It is never auto-loaded** — if found, ask whether to pass `--config kingfisher.yaml` explicitly; if not found, say defaults apply.
- Check for a baseline file (`baseline-file.yml`, `baseline.json`, or similar committed near the repo root). Found → ask whether to pass `--baseline-file`; a scan without it re-reports the entire existing backlog as if it were new.

### Layer 3 — Trade-offs (surface where a wrong default causes real harm)

```
A few decisions worth making explicitly (Enter accepts the recommendation):

  • Gate threshold, for `ci`/`triage` on a repo that's never run this
    before [205 — confirmed-live only]:
      205  — fail only on a validated, still-active credential (RECOMMENDED
             for day one; low noise, every failure is real)
      200  — fail on any candidate, live or not (stricter, but a first run
             on an established repo typically surfaces a long tail of test
             fixtures and documented example keys like AKIAIOSFODNN7EXAMPLE)
    Move from 205 to 200 once a baseline absorbs the existing backlog.

  • Suppressing a known-fake finding [baseline, not --skip-word]:
    A committed baseline is reviewable, repository-scoped, and shows exactly
    what was accepted and when. `--skip-word`/`--skip-regex` are pattern-wide
    and silently swallow anything matching, including a future real secret
    that happens to contain the same word. Reach for skip-word/regex only for
    a fixture pattern that recurs across many files (e.g. every test file
    uses the literal string `EXAMPLE`); use the baseline for one-off accepts.

  • `--alert-include-secret` [off]: puts the literal secret value into the
    chat/webhook payload. Recommend leaving this off — a Slack alert channel
    is not a secrets vault, and the alert itself becomes a second place the
    secret now lives. Turn it on only for a locked-down, need-to-know sink,
    and say so explicitly if the user asks for it anyway.

  • Container image, for `ci` [pinned digest, not `latest`]: `:latest`
    moves under you, and so can a version tag; pin
    `ghcr.io/mongodb/kingfisher@sha256:<digest>` (the digest behind a
    release tag) for reproducible CI.
```

Ask these only when the situation triggers them:

| Trigger | Question |
|---|---|
| `revoke` requested | "This kills a live credential with no undo. Confirm: validated as still live, owner identified, replacement ready to redeploy? (y/N)" |
| A remote or platform-target scan command, or a live-validation or `--blast-radius` command, about to be printed | "This may authenticate against a live provider or pull private organizational content (Slack/Jira/Confluence/Teams). Confirm you're authorized to scan this target. You then run the command in your own terminal. (y/N)" |
| `ci` mode, repo has never run kingfisher | "First run on this repo typically surfaces a long tail of test fixtures. Gate on 205 (confirmed-live) and build a baseline, or gate on 200 immediately?" |
| `baseline` mode, `--manage-baseline` about to run with a narrower `--rule`/`--exclude`/path scope than a prior baseline run | "This baseline run's scope is narrower than usual. `--manage-baseline` replaces this repository's section with exactly what this run finds — narrower scope can prune real, still-valid entries. Proceed, or widen scope to match the original baseline run?" |
| `config` mode about to write a file | "Write `kingfisher.yaml`? (y/N)" — show the full proposed file first |
| Repo already has a kingfisher CI workflow | "A kingfisher workflow already exists at `<path>`. Update it in place, or add a second one?" |
| Finding is `assumed` (not `verified_active`) and the user is treating it as confirmed | State plainly: `assumed` is high-confidence but not network-checked. Print the live-validation scan command (`scan` mode), or the `kingfisher validate` command for that string (`validate` mode), for the user to run. |

Two things have a fixed answer, so the wizard has no question for them: output format for a quick local check (default `pretty`; it is asked only for `ci`/automation, where `sarif`/`json`/`toon` matter), and looking for a `kingfisher.yaml` or baseline file (a read-only check that always runs; whether to pass a file it finds is still asked, per Layer 2). Installing kingfisher is not a step of this command at all: when it is missing, point to the official installation guide (Layer 2).

---

## Mode: scan

The everyday run. Local and offline: every scan this command runs takes a local path or a local Git checkout and passes `--no-validate`, so no candidate is sent to a provider and nothing signs in to a remote system. Default rule set, working tree + history.

```bash
# Local checkout: static only, nothing is validated over the network
kingfisher scan /path/to/code --no-validate --redact

# Skip history if you only care about the current working tree
kingfisher scan /path/to/code --git-history=none --no-validate --redact
```

Live validation is the user's step, the same way `validate` and `revoke` are. Kingfisher validates by default, so the command is the same scan without `--no-validate`. After the authorization question (Layer 2), print it for the user's own terminal and ask for the counts by outcome it reports; the output is redacted, so it carries no secret value:

```bash
# Run in your own terminal. Each candidate is sent to its provider to see
# whether it still authenticates.
kingfisher scan /path/to/code --redact
```

A remote or platform target is the user's step as well (Layer 2). After the authorization question, print the command from `references/kingfisher.md` → Platform-specific targets for the user's own terminal, name the variable it needs, and ask for the redacted summary: counts by rule and by outcome, and file paths.

```bash
# Run in your own terminal, in a shell where KF_GITHUB_TOKEN is already set.
# Kingfisher reads the variable itself. Do not paste its value into the chat.
kingfisher scan github --organization my-org --repo-clone-limit 500 --redact
```

**Every scan this command runs carries `--redact`**, in every mode, and so does every scan command it prints. It replaces each finding's value with a one-way hash, so a found secret is never printed into the conversation; `file:line`, rule id and validation outcome are still reported, and they are all the report below needs.

Report in this order:

1. **Verdict** — one line: clean, or candidates found and not live-checked. Say "confirmed-live secrets present" only from the validated run the user reports.
2. **Counts by outcome** — a `--no-validate` scan checks nothing against a provider (`not_attempted`). From the user's validated run: `verified_active` (network-confirmed), `assumed` (high-confidence, not checked), everything else grouped as "other" — this distinction is the whole point of running Kingfisher instead of a pattern scanner.
3. **Findings**, live-confirmed first, each with `file:line`, rule id (`betterleaks.*`/`veles.*`), and outcome.
4. **History note** — if this was a local path scan, mention that filesystem + history means a tracked-file secret can appear twice; if that inflates the count, offer `--git-history=none` for a cleaner working-tree-only view.
5. **Next step** — one concrete command: `validate`/`revoke` for a live secret, `triage` if there are several, `baseline` if this is the first run on an established repo.

## Mode: audit

Deep sweep for a human security review. Not a CI gate.

```bash
# Run by this command: offline, every candidate, nothing validated
kingfisher scan /path/to/repo \
  --confidence low \
  --no-validate \
  --redact
```

Low confidence surfaces more candidates, including likely false positives; this mode is for a human to triage, not a pass/fail signal. For a remote or platform target the whole audit is the user's step: print the platform command with `--confidence low --redact` for their own terminal, as `scan` mode does.

Live validation and blast radius are the user's step. Blast-radius mapping authenticates against each validated credential's provider, so confirm authorization first (Layer 2 gate), then print this for the user's own terminal and ask for the outcome counts and the mapped identities it reports:

```bash
# Run in your own terminal. Validates each candidate against its provider and
# maps what every live credential can reach.
kingfisher scan /path/to/repo \
  --confidence low \
  --validation-filter all \
  --blast-radius \
  --redact
```

From the offline scan alone every finding is **candidate, unconfirmed**. Once the user reports the validated run, present findings in three buckets: **confirmed live** (act now), **candidate, unconfirmed** (needs `validate` or manual review), **provider-mapped** (blast-radius resolved an identity and reachable resources — highest priority regardless of confidence, because the access is now known concretely).

## Mode: validate

Direct check on one known secret — no scan, no file context needed.

**The secret never enters this conversation.** Never ask the user for the value, and never put one on a command line yourself: print the command with a `YOUR_...` placeholder, have the user run it in their own terminal with the value from the reported `file:line`, and ask only for the verdict it printed. A secret pasted into the chat is stored in the session transcript and sent to the model, which leaks a second time the credential being investigated. If the user pastes one anyway, do not repeat it or run anything with it; say that it now needs rotating whatever the verdict, and continue with the placeholder command.

```bash
# Run in your own terminal, with the real value in place of the placeholder
kingfisher validate --rule github-pat "YOUR_GITHUB_TOKEN"

# Or let kingfisher read it from stdin (`-`), which keeps it out of shell
# history: in your own terminal, enter the value when the command waits for
# input, then press Enter and Ctrl-D. The value never goes into the chat.
kingfisher validate --rule github-pat -

# Validator needs an extra component
kingfisher validate --rule aws-access-token \
  --var AWS_SECRET_ACCESS_KEY="YOUR_AWS_SECRET_ACCESS_KEY" \
  "YOUR_AWS_ACCESS_KEY_ID"
```

Use the shortest rule selector that resolves (`github-pat`, not `betterleaks.github-pat` — the prefix is optional). When the user reports the verdict, state it plainly: live or not, and if live, hand off to `revoke` immediately rather than waiting to be asked — a validated-live credential is a standing incident until it's rotated or killed.

## Mode: revoke

**Destructive. No dry-run, no undo.** State the blast radius before running, every time: this kills a live credential; anything currently authenticating with it — including production workloads the requester may not know about — loses access the instant it succeeds. Rollback is "issue a new credential and redeploy it," not "undo this command."

Required gate, no exceptions: confirm (1) the credential was validated as still live, (2) an owner or system has been identified, (3) a replacement is ready to redeploy. If any of the three is unconfirmed, say so and stop — do not revoke "to be safe."

As in `validate`, the secret never enters this conversation: once the gate is confirmed, print the command with a `YOUR_...` placeholder and have the user run it in their own terminal.

```bash
# Run in your own terminal, with the real value in place of the placeholder
# (or `-` in its place, to have kingfisher read it from stdin)
kingfisher revoke --rule github-pat "YOUR_GITHUB_TOKEN"

# AWS: secret key positional, access-key ID via --var
kingfisher revoke --rule aws-access-token \
  --var AKID=YOUR_AWS_ACCESS_KEY_ID \
  "YOUR_AWS_SECRET_ACCESS_KEY"
```

After a successful revoke, have the user re-run `validate` on the same string to confirm it's actually dead — a revocation call returning success is not the same as the provider having applied it instantly on every downstream cache.

## Mode: baseline

Track only new secrets against an established, repository-aware baseline.

```bash
# Create — low confidence to capture every existing candidate once
kingfisher scan /path/to/code \
  --confidence low \
  --manage-baseline \
  --baseline-file ./baseline-file.yml \
  --no-validate \
  --redact

# Use on every later scan
kingfisher scan /path/to/code --baseline-file ./baseline-file.yml --no-validate --redact
```

State the two gotchas from `references/kingfisher.md` → Baseline before running an update: `--manage-baseline` replaces the *scanned* repository's section with exactly what that run finds (narrower scope than the original creation run silently prunes still-valid entries), and a failed repository worker leaves the whole file untouched rather than partially updating it. Recommend committing the baseline file and reviewing diffs to it in PR review, the same way a `zizmor.yml` `ignore:` list gets reviewed — an unreviewed, ever-growing baseline is a backlog nobody is actually looking at.

## Mode: triage

Walk findings **one at a time**. For each, in order:

1. **Confirm the outcome.** `verified_active` → live, act now. `assumed` → high-confidence but not network-checked; offer `validate` to confirm before deciding urgency. Anything else → likely noise, but don't assume — check why validation was skipped or inconclusive (missing endpoint config, rate-limited, validator doesn't exist for this rule) before dismissing it.
2. **If live:** `validate` if not already confirmed → identify owner and rotation path → `revoke`.
3. **If a true positive but rotation is already in flight:** accept it into the baseline with the rotation ticket noted, don't just delete the finding from view.
4. **If a genuine false positive (test fixture, documented example key):** accept via baseline for a one-off, or `--skip-word`/`--skip-regex` in `kingfisher.yaml` for a pattern that recurs across many files. Never disable an entire rule family to silence one fixture — that hides every future real secret matching that rule too.
5. **If it's real but the fix is "this needs a design change"** (e.g., a whole class of workloads still using static keys) — say so plainly and scope it as separate work, don't fold it into this triage pass.

Every acceptance needs a stated reason — a bare baseline entry or skip-word with no context is indistinguishable from an accident later.

## Mode: config

Generate or repair `kingfisher.yaml`. Show the complete proposed file and get approval before writing.

Generate it *from* the flags the user already wants as scan defaults — don't hand-write the YAML:

```bash
kingfisher config init \
  --confidence high \
  --redact \
  --exclude vendor/ \
  --exclude '**/node_modules/**' \
  --format sarif \
  --output ./kingfisher.sarif \
  > kingfisher.yaml
```

**Never pass `--alert-webhook` to `config init`.** A webhook URL is a bearer credential, and `kingfisher.yaml` is meant to be committed — baking a webhook in serializes that credential straight into git. Leave webhooks out of the generated file and add them at scan time instead (`--alert-webhook "YOUR_SLACK_WEBHOOK_URL"`); in CI the URL comes from a CI secret mapped through the step's `env:`, per `references/kingfisher.md` → CI pattern.

State plainly, once, because it trips people: **this file is never auto-discovered.** Every invocation, local or CI, needs `--config kingfisher.yaml` explicitly or the file has no effect. Walk through: confidence/redaction defaults, exclude globs, skip-words for known fixture patterns, and output format/path — and remind that alert webhooks belong at runtime, not in this file, and that scan-target inputs (paths, org/user/bucket flags, auth tokens) are deliberately **not** config-overridable; they stay on the CLI.

## Mode: ci

Ask which shape is wanted before generating:

```
How should this gate behave?
  a. Hard-fail check    → the job goes red on findings (you choose 200 vs 205)
  b. SARIF alerts       → findings become code-scanning alerts; job stays green,
                           blocking is a ruleset decision, not a workflow-exit decision
  c. Both               → alerts for visibility, plus a separate failing check
  d. Runner binary      → no container; install a verified release binary
                           per the official guide

Enter a, b, c, or d:
```

There is no official `mongodb/kingfisher-action` — say this plainly if the user expects one. Copy the matching template from `references/kingfisher.md` → CI integration (Options A–C). Options A and B run the scanner's container image pinned by digest and already SHA-pin `actions/checkout` and `upload-sarif`; Option C points to the official guide for a verified release binary on the runner.

Ask the rollout question from Layer 3 before finalizing threshold: gate on `205` (confirmed-live) for a repo's first run, or `200` (any candidate) if a baseline already absorbs the backlog. Never default a first-time gate to `200` without asking — see `references/kingfisher.md` → "Rolling this out on a repo that has never run it."

## Mode: precommit

Show this change to `.pre-commit-config.yaml` and write it only after the user says yes:

```yaml
# .pre-commit-config.yaml
repos:
  - repo: https://github.com/mongodb/kingfisher
    rev: v2.13.0
    hooks:
      - id: kingfisher
        args: [scan, ., --staged, --quiet, --no-update-check, --redact]
```

The full `args` list is required because `pre-commit` replaces the hook's default arguments. The `kingfisher` hook runs the binary on `PATH`, so the user needs it installed first (Layer 2 check). Never use `kingfisher-auto` or `kingfisher-docker`: when the hook runs, they download the binary (`latest` by default, unverified) or pull `ghcr.io/mongodb/kingfisher:latest`.

Turning the hook on is the user's step: print `pre-commit install` for them to run in the repository, and do not run it yourself. Say what will run: pre-commit fetches the hook definition from the `mongodb/kingfisher` repository at the pinned `rev` when the hook is installed or first run, and each commit then runs the `kingfisher` binary already on `PATH` with the `args` above.

State the caveat every time: a local hook cannot stop a contributor who bypasses local hooks, or a clone that skipped hook install. It's a fast first line, not the control — the CI gate (`ci` mode) is what actually enforces this. Offer the Husky variant if the repo is Node.js-based (`references/kingfisher.md` → Pre-commit and Husky): its setup and the line appended to `.husky/pre-commit` are commands printed for the user to run themselves.

## Mode: explain

Given a rule id (`betterleaks.github-pat`), an exit code, or a validation outcome, produce:

1. **What it is** — the mechanism (a rule's detection pattern, or what an exit code/outcome actually asserts).
2. **Why it matters here** — in terms of this specific finding or gate, not generically.
3. **What to do next** — `validate`, `revoke`, `baseline`, or "this needs a design change," per the triage decision tree.
4. **Version note**, if relevant — e.g. the `kingfisher.*` → `betterleaks.*`/`veles.*` rename in v2.0, and that the compatibility alias is scheduled for removal.

Never invent a rule id, exit code, or flag. Pull from `references/kingfisher.md`; if it's not there, say so and point at the linked upstream docs rather than guessing.

## Corner cases

Checked against the Kingfisher v2.13.0 docs. Every rerun below is a local scan and keeps `--no-validate --redact`.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A secret known to be in a file is not reported | A `kingfisher:ignore` directive on that line, or next to a multi-line value, silences it | Rerun with `--no-ignore` | Report the finding and say that the directive hides it from every normal scan |
| Fewer findings than places the secret appears | Repeated credential content is grouped into one finding by default | Rerun with `--no-dedup` | List every location in the report |
| A very large file shows no findings | Files over 256 MB are skipped by default | Check the file size; rerun with `--max-file-size <MB>` (`0` means no cap) | Call the file skipped, not clean, until the rerun |
| The baseline file holds more entries than the scan listed | `--manage-baseline` turns on `--no-dedup`, so every occurrence is recorded | Compare with a `--no-dedup` scan | Expected; leave the entries |

---

## Agent behavior

### Intent classification

Before asking anything, classify the free-text request:

| Intent signals | Mode |
|---|---|
| "scan for secrets", "did we leak a key", "check my repo/history" | `scan` |
| "full sweep", "security review", "audit", "before I ship", "map blast radius" | `audit` |
| "is this key still valid/live", "check this credential" | `validate` |
| "revoke", "kill this token/key", "rotate this now" | `revoke` |
| "only show new secrets", "ignore existing findings", "track new leaks" | `baseline` |
| "too noisy", "false positive", "help me decide", "which of these matter" | `triage` |
| "kingfisher.yaml", "set defaults for scanning", "config" | `config` |
| "CI", "PR check", "block merges on secrets", "gate" | `ci` |
| "pre-commit", "before I commit", "local hook", "husky" | `precommit` |
| "what does this mean", "why is this flagged", a bare rule id or exit code | `explain` |
| "scan our GitHub org / Slack / Jira / S3 bucket / Docker image" | `scan` or `audit` with the platform target from Layer 2: **confirm authorization, then print the command for the user's own terminal** and work from the redacted summary they report |
| "hardcoded secret pattern check as part of a CVE scan" | → `/platform-skills:trivy` `secrets` mode |
| "is my workflow's secrets: usage safe" | → `/platform-skills:zizmor` |
| "how should I store/rotate secrets in my cluster" | → `/platform-skills:secrets` |

### Never do these

- **Never let a secret value into the conversation.** Never ask for one, never repeat one, never run `validate` or `revoke` with one on the command line: print the command with a `YOUR_...` placeholder for the user to run in their own terminal. The transcript is one more place the secret would then live.
- **Never run a scan without `--redact`.** Unredacted output prints every found secret into the conversation.
- **Never hand over a `revoke` command without the three-part confirmation** (validated live, owner identified, replacement ready). No exceptions, even under time pressure — a wrong revoke is an outage, not a rollback.
- **Never run a scan without `--no-validate`, and never run `--blast-radius` yourself.** Live validation and blast radius are commands printed for the user's own terminal, and only after they confirm authorization.
- **Never run a scan of a remote or platform target yourself, and never print one without confirming authorization first.** A Git URL, an org or repository over a provider API, a Slack/Jira/Confluence/Teams/Postman search, a bucket and a registry image are commands for the user's own terminal, with `--redact`. These pull from live systems the requester may not have unrestricted rights to inspect.
- **Never ask the user to paste, export or show a token, and never set, read, echo or check the value of a `KF_*` variable or a cloud credential.** Name the variable the command needs and leave setting it to the user.
- **Never treat an `assumed` finding as network-confirmed.** Say "high-confidence, not live-checked" every time one is reported, not just the first time.
- **Never gate a first-time CI rollout on exit code `200`** without surfacing the "long tail of fixtures" trade-off from Layer 3 — an established repo's first run will otherwise fail every PR on day one and get routed around.
- **Never suggest disabling an entire rule family to silence one fixture.** Use a baseline entry or a scoped `skip-word`/`skip-regex` instead — disabling hides every future real secret matching that rule too.
- **Never turn on `--alert-include-secret` without saying, explicitly, that the literal secret value will land in the alert payload.**
- **Never invent a rule id, CLI flag, exit code, or `kingfisher.yaml` key.** Everything here follows the Kingfisher documentation at v2.13.0, the version this skill pins: every Kingfisher flag named was found in those docs, and nothing was confirmed by a live run. Anything not in `references/kingfisher.md` needs the linked upstream docs checked first.
- **Never claim there's an official `mongodb/kingfisher-action`.** There isn't, as of this writing — the CI templates run a digest-pinned container image.

### Always do these

- **State the validation outcome distinction on every report:** live-confirmed vs. high-confidence-unconfirmed vs. everything else, and say "not live-checked" for every finding until the user reports a validated run. This is the entire value proposition over a pattern-only scanner — don't let it get flattened into "N findings."
- **Confirm authorization before printing the command for any privileged action** — live validation, blast-radius, revoke, or a platform-target/SaaS-content scan — every time, not just the first time in a session.
- **After a command the user ran, ask only for the redacted summary:** counts by rule and by outcome, and file paths. Never a secret value, never a token.
- **Recommend a baseline before recommending a hard CI gate** on any repo that hasn't run Kingfisher before.
- **After a `revoke`, recommend re-validating** the same string to confirm the provider actually applied it.
- **Hand off to `/platform-skills:secrets`** when the conversation shifts from "did this leak" to "how should we store this properly going forward."

---

## Cross-references

- `/platform-skills:trivy` — fast offline secret-pattern scanning bundled with CVE/license checks; first-pass complement, not a substitute
- `/platform-skills:secrets` — ESO/Sealed Secrets design and rotation runbooks for secrets living *inside* the cluster
- `/platform-skills:zizmor` — GitHub Actions `secrets:` context safety; audits workflow definitions, not file contents
- `/platform-skills:supply-chain` — Cosign signing, SBOM, SLSA provenance for what a pipeline produces
- `/platform-skills:github-actions` — the CI workflow itself: OIDC, token scoping, job graph design
- `/platform-skills:preflight` — production-readiness sweep across mixed file types, including a secrets check
- `/platform-skills:self-improve` — after closing out a real finding here, offer to log the incident with `/platform-skills:self-improve log`
