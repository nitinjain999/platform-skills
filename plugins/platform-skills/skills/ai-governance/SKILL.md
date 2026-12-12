---
name: ai-governance
description: "Generate policy gates for AI coding agents: hooks that deny protected edits and risky commands, plus a merge check. Use when asked to add an AI policy gate, stop AI agents editing secrets or workflows, or explain or dry-run .ai-governance.yaml. Not for agent files: use setup-agents for that."
argument-hint: "[generate|check|audit|explain] [path]"
title: "AI Governance Command"
sidebar_label: "ai-governance"
custom_edit_url: null
---

Generate and enforce a policy gate for AI coding agents operating on this repo: real-time session hooks for Copilot and Claude Code, plus a merge-time GitHub Actions check that catches anything the hooks miss.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/ai-governance.md` before responding.

---

## Interactive Wizard (fires when no arguments are provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. generate — scaffold policy, evaluator, hooks, and merge-time check
  2. check    — dry-run the evaluator against a path, command, or diff
  3. audit    — scan repos in an org for policy presence, tier, and drift
  4. explain  — plain-English translation of an existing .ai-governance.yaml

Enter 1-4 or mode name:
```

**Q2 — Context** (after mode selected, one at a time):
- **generate**: `Which default policy pack? (terraform / kubernetes / generic / blank)`
- **check**: `Give me a file path, a command string, or a diff range (e.g. main...HEAD) to test:`
- **audit**: `Which org or repo list should I scan?`
- **explain**: `Path to the .ai-governance.yaml to explain (default: ./.ai-governance.yaml):`

Then proceed into the relevant mode below.

---

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode: generate

Scaffold the policy file, evaluator, session hooks, and merge-time check for this repo.

Steps:

1. Detect which AI tools are configured (`.github/copilot/`, `.claude/`, `.cursor/`, `.codex/` if present) and which CI system is in use — reuse the scan approach `setup-agents.md` already implements; do not reimplement it.

2. Write `.ai-governance.yaml` with the chosen default pack. All packs share this shape; only `protected_paths` differs:

   **generic:**
   ```yaml
   version: 1
   source: local
   enforcement: audit
   protected_paths:
     - ".github/workflows/**"
     - ".github/hooks/**"
     - ".claude/settings.json"
     - ".ai-governance.yaml"
     - ".ai-governance/**"
     - "**/secrets/**"
   denied_commands:
     - "rm -rf"
     - "git push --force"
   max_diff_files: 25
   require_disclosure: true
   ```

   **terraform** (adds): `"**/*.tfstate"`, `"iam/**"` to `protected_paths`; adds `"terraform apply"` to `denied_commands`.

   **kubernetes** (adds): `"**/rbac/**"`, `"**/*secret*.yaml"` to `protected_paths`; adds `"kubectl delete"` to `denied_commands`.

   **blank**: same shape, empty `protected_paths`/`denied_commands` — for a team that wants to author its own list from the CODEOWNERS-mandatory paths onward.

3. Copy the evaluator into the target repo, executable bit set:
   ```bash
   mkdir -p .ai-governance
   cp "$PLATFORM_SKILLS_HOME/examples/ai-governance/evaluate.sh" .ai-governance/evaluate.sh
   chmod +x .ai-governance/evaluate.sh
   ```

4. Check for `yq` v4 (`command -v yq && yq --version`). If it is missing, stop and ask the user to install it: Homebrew (`brew install yq`) on macOS, their distribution's package, or a release binary from github.com/mikefarah/yq/releases checked against its published checksum. Never install it yourself. It needs `sudo`, and this binary parses the file that decides what the agent may touch, so where it comes from is the user's call. In CI, `ubuntu-latest` already ships yq v4, and `examples/ai-governance/ai-governance-check.yml` pins and verifies its own copy.

5. Write `.github/hooks/preToolUse.json`:
   ```json
   {
     "version": 1,
     "hooks": {
       "preToolUse": [
         {"type": "command", "bash": ".ai-governance/evaluate.sh --mode=hook --platform=copilot --event=preToolUse", "timeoutSec": 10}
       ]
     }
   }
   ```
   And `.github/hooks/postToolUse.json` (same shape, `--event=postToolUse`). This one is not a second gate. `--event=postToolUse` short-circuits before the policy is even loaded: it appends one `completed` line to the audit log, emits no decision, and exits 0. It never re-evaluates `protected_paths` or `denied_commands` — the call has already run by then, and re-deciding would duplicate the audit line `preToolUse` already wrote for the same call under `audit` or `warn`:
   ```json
   {
     "version": 1,
     "hooks": {
       "postToolUse": [
         {"type": "command", "bash": ".ai-governance/evaluate.sh --mode=hook --platform=copilot --event=postToolUse", "timeoutSec": 10}
       ]
     }
   }
   ```

   **On Claude Code, prefer the plugin:** with `platform-guardrails@platform-skills` enabled, the `PreToolUse`/`PostToolUse` gate already ships from the plugin and switches on in any project that commits `.ai-governance.yaml`. Skip the settings merge below in that case (a second wiring would evaluate every call twice), and keep only the policy file and `.ai-governance/` assets in the repository.

6. **Merge, never overwrite** `.claude/settings.json`.

   Claude Code's `settings.json` hook registration is **three levels deep**, not two: each event key holds an array of *matcher-group* objects, and each matcher group holds its own inner `hooks` array of handler objects. `matcher` is optional — omitting it means "match every tool call", which is what this policy wants (every call gets evaluated, not just one tool):
   ```json
   {
     "hooks": {
       "PreToolUse": [
         {
           "hooks": [
             {"type": "command", "command": ".ai-governance/evaluate.sh --mode=hook --platform=claude --event=PreToolUse"}
           ]
         }
       ]
     }
   }
   ```

   Merge into that structure with `jq`, appending a new matcher group whether or not the event key already has entries, and skipping the append if this exact command is already registered so re-running `generate` is idempotent:
   ```bash
   PRE_CMD='.ai-governance/evaluate.sh --mode=hook --platform=claude --event=PreToolUse'
   POST_CMD='.ai-governance/evaluate.sh --mode=hook --platform=claude --event=PostToolUse'

   mkdir -p .claude
   [[ -f .claude/settings.json ]] || echo '{}' > .claude/settings.json

   jq --arg pre "$PRE_CMD" --arg post "$POST_CMD" '
     def add_group($event; $cmd):
       if [ (.hooks[$event] // [])[] | (.hooks // [])[]? | select(.command == $cmd) ] | length > 0
       then .
       else .hooks[$event] = ((.hooks[$event] // []) + [{"hooks": [{"type": "command", "command": $cmd}]}])
       end;
     add_group("PreToolUse"; $pre) | add_group("PostToolUse"; $post)
   ' .claude/settings.json > .claude/settings.json.tmp \
     && mv .claude/settings.json.tmp .claude/settings.json
   ```

   `(.hooks[$event] // [])` is what makes this safe on a file that has no `hooks` key, has `hooks` but not this event, or already has other matcher groups registered for this event. Never write `.hooks.PreToolUse = [...]` — that discards any matcher group the user already had.

7. Write `.github/workflows/ai-governance-check.yml` (copy from `$PLATFORM_SKILLS_HOME/examples/ai-governance/ai-governance-check.yml`) — this fetches the **base branch's** copy of the evaluator and policy before running, not the PR's own copy (see references/ai-governance.md's "Trusted verifier" section for why).

   **Bootstrap ordering — state this explicitly, don't let the user find out from a failing check:** the workflow's `git show origin/<base>:.ai-governance/evaluate.sh` has nothing to read until a copy of the evaluator and policy already exists *on the base branch*. The very first PR that runs `generate` is, by definition, the PR that would create those files — so if that same PR also enables the required check, the check fails on its own PR before anything is on `main` to fetch. Sequence it in two stages:
   1. Land `.ai-governance.yaml`, `.ai-governance/evaluate.sh`, the hook configs, and the workflow file in a normal PR, merged **without** the check marked as required yet — it will run (and may fail-open on the `git show`, which is fine for this one merge) but nothing blocks on it.
   2. Only after that PR is on the base branch, do step 9's branch-protection change, making the check required from that point on. Every PR after this one has a real base-branch copy to fetch.

8. Add `.ai-governance/audit.log` to `.gitignore` — it can contain command text and file paths that may carry secrets, and must never be committed:
   ```bash
   grep -qxF '.ai-governance/audit.log' .gitignore 2>/dev/null || echo '.ai-governance/audit.log' >> .gitignore
   ```

9. Print the exact branch-protection step (Settings → Branches → the target branch's ruleset → require the `ai-governance` check) and the exact CODEOWNERS lines to add — and print it as a **follow-up step to run after the bootstrap PR above has merged**, not alongside this PR:
   ```
   .ai-governance.yaml           @your-org/platform-team
   .ai-governance/               @your-org/platform-team
   .github/hooks/                @your-org/platform-team
   .github/workflows/ai-governance-check.yml  @your-org/platform-team
   .claude/settings.json         @your-org/platform-team
   ```
   State explicitly: this command cannot set branch protection or write CODEOWNERS itself — no repo-admin scope is assumed.

**Validation:**
```bash
printf '%s\0' ".github/workflows/release.yml" | .ai-governance/evaluate.sh --mode=ci --policy=.ai-governance.yaml; echo "exit=$?"
# Under enforcement: block → {"permissionDecision":"deny","permissionDecisionReason":"..."}, exit=2
# Under enforcement: warn  → no output, exit=0, plus a would_deny_warn line in .ai-governance/audit.log
#                            (the workflow reads those lines and posts the PR comment)
# Under enforcement: audit → no output, exit=0, plus a would_deny line in .ai-governance/audit.log
```

A call or diff that passes prints nothing and exits 0, on both platforms and in CI. Only a deny prints a decision. The evaluator never prints an explicit allow decision: from a `PreToolUse` hook, that would skip Claude Code's own permission prompt, so the governance gate would loosen the user's controls instead of adding to them. With no output, the call goes through the normal permission flow.

One exception to the tier table, worth stating when you hand this over: a diff that touches a governance asset (`.ai-governance.yaml`, `.ai-governance/**`, `.github/hooks/**`, `.github/workflows/ai-governance-check.yml`, `.claude/settings.json`) **and** another protected path denies under every tier, `audit` included. Otherwise a single PR could switch off the gate and change what it was guarding at the same time. Changing a governance asset on its own is an ordinary `protected_paths` hit and follows the tier as normal.

## Mode: check

Dry-run the evaluator against a path, a command string, or a diff range, without a live agent session.

Steps:

1. Accept a path (file edit test), a command string (bash test), or a diff range (`check --diff main...HEAD`).
2. Always pass `--platform=none`. That is the evaluator's platform-neutral renderer: it prints `{"decision":…,"rule":…,"reason":…}` instead of a Copilot or Claude envelope, because a platform engineer tuning policy needs the rule that fired, not a vendor transport format. It also writes nothing to `.ai-governance/audit.log`, so a dry run never leaves fake entries in the real audit trail:
   ```bash
   # File edit test — an edit payload, so this is write intent
   echo '{"toolName":"edit","toolArgs":{"path":".github/workflows/release.yml","content":"x"}}' \
     | .ai-governance/evaluate.sh --mode=hook --platform=none
   # → {"decision":"deny","rule":"protected_paths","reason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}

   # Command string test — denied_commands, not protected_paths
   echo '{"toolName":"bash","toolArgs":{"command":"terraform apply -auto-approve"}}' \
     | .ai-governance/evaluate.sh --mode=hook --platform=none
   # → {"decision":"deny","rule":"denied_commands","reason":"denied_commands: terraform apply"}

   # Diff range test — every rule evaluated in one pass, codes joined and deduped.
   # --base-ref is required here, not optional: without it, `require_disclosure`
   # has no commit range to inspect and is itself a violation (see point 4 below),
   # not a silently-skipped rule.
   git diff -z --name-only main...HEAD \
     | .ai-governance/evaluate.sh --mode=ci --platform=none --base-ref=main
   # → {"decision":"deny","rule":"protected_paths,max_diff_files","reason":"protected_paths: iam/** (iam/policy.json); max_diff_files: 31 > 25"}
   ```
   Exit code is `0` for allow and `2` for deny, so this is scriptable.
3. Report each decision with the matching rule (which `protected_paths` glob or `denied_commands` entry fired), so the policy can be tuned before rollout.
4. Three things to say out loud when reporting, because they change what the result means:
   - A `deny` here is what the rules say, **not** what the current tier does. `--platform=none` reports the tier-resolved decision, so under `enforcement: audit` or `warn` a matching rule renders as `allow` — run `check` against a copy of the policy with `enforcement: block` to see the rule set on its own.
   - `protected_paths` only fires on write intent. A `Read` against a protected path is allowed by design, so testing with a read-shaped payload will always come back `allow`.
   - If `require_disclosure: true` and `--base-ref` is omitted from a `--mode=ci` invocation, that is itself a `require_disclosure` finding — not a rule that silently didn't run. Always pass `--base-ref` when disclosure enforcement is on.

## Mode: audit

Scan repos in an org for policy presence, enforcement tier, and hook/policy drift — no infrastructure required.

Steps:

1. Accept an org or list of repos (`gh api` via existing auth, same pattern as `triage.md`'s comment-fetching).
2. For each repo: check for `.ai-governance.yaml` presence, current `enforcement` tier, and whether the generated hook files match what the current policy would generate (hash comparison, not full regeneration):
   Ask the API for the raw file rather than fetching base64 `.content` and decoding it — the decode flag is `-d` on GNU coreutils and `-D` on macOS/BSD, so a decode step here is a portability bug waiting on whoever runs it next:
   ```bash
   gh api "orgs/<org>/repos" --paginate --jq '.[].full_name' | while read -r repo; do
     policy="$(gh api "repos/$repo/contents/.ai-governance.yaml" \
       -H "Accept: application/vnd.github.raw" 2>/dev/null)"
     if [[ -z "$policy" ]]; then
       echo "$repo: not adopted"
     else
       tier="$(echo "$policy" | yq eval '.enforcement' -)"
       echo "$repo: enforcement=$tier"
     fi
   done
   ```
3. Report: adoption rate, tier breakdown, and any repo where hooks are stale relative to its own policy file.

This is the fleet-visibility value normally associated with durable audit ingestion (Phase 4), delivered here via `gh api` with zero infrastructure — it degrades in reach, not in kind, without it.

## Mode: explain

Translate an existing `.ai-governance.yaml` into plain English — same shape as `opa.md`'s `explain` mode.

Steps:

1. Read the policy file.
2. Describe in plain language: what paths are protected and why they matter, what commands are denied and their risk, what enforcement tier is active and what a developer will actually see when a rule fires under that tier, and whether `require_disclosure` is active.
3. If `enforcement: audit`, explicitly say so: "no rule currently blocks anything — violations are logged only."

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Every tool call is denied with `policy_load_failed: yq not installed` | The evaluator fails closed when it cannot read the policy (`evaluate.sh`) | `command -v yq` | Ask the user to install yq v4 (generate step 4). Never install it, and do not remove the hook to get unblocked |
| A protected path is edited and nothing objects | The evaluator lost its executable bit, so the hook exits 126 (`Permission denied`). Claude Code treats any exit code other than 0 or 2 as a non-blocking error (v2.1.346 hooks reference), so the call goes through | `git ls-files -s .ai-governance/evaluate.sh` shows `100644` instead of `100755` | `chmod +x .ai-governance/evaluate.sh` and `git update-index --chmod=+x .ai-governance/evaluate.sh`, then commit when the user agrees |
| No session hook fires on either client | `disableAllHooks` is on. In Claude Code, `"disableAllHooks": true` in a settings file switches all hooks off. In Copilot, only policy hooks survive it | `grep -rn disableAllHooks .claude/ ~/.claude/settings.json`; for Copilot, ask the user to check their own Copilot settings | Say that the session gate is off and that only the merge-time check still applies. Turning hooks back on is the user's decision |
| Each call is evaluated twice on Claude Code | The `platform-guardrails` plugin and `.claude/settings.json` both wire the evaluator | `grep -n evaluate.sh .claude/settings.json` with the plugin enabled | Keep one wiring: show the settings entries and ask before removing them |
