# Maintainer automations for Claude Code and Copilot: design

**Date:** 2026-12-13
**Status:** Approved

---

## Why

Several rules for working on this repository exist only as text that an agent has to remember:

- `CLAUDE.md` says never to hand-edit `plugins/platform-skills/` or `plugins/directory/`. Scripts generate both folders, and only a release PR rebuilds them.
- Shipped Markdown in `skills/` and `references/` must pass `scripts/directory-scan.sh`. A miss currently shows up only after a push, when CI or the directory portal flags it.
- A release has three stop points: the content PR, the pin PR and the tag. The pin step was a throwaway script in a scratch folder.
- The method that found every directory-portal finding in 2.0.3 and 2.0.4 lives only in session notes. It splits files into probe copies, pushes a probe branch and reads the scan.
- `CLAUDE.md` asks for every command, flag and API field to be checked against the vendor's docs before it is written. On #308, Copilot review caught three that weren't: the Velero plugin version pairing, `kubectl describe` printing a token, and the `oc rsh` flag order.

People work on this repository with Claude Code and with GitHub Copilot, in VS Code, the Copilot CLI and the cloud agent. The same guardrails should hold in all of them.

## Goals

1. When an agent tries to edit a file under `plugins/platform-skills/` or `plugins/directory/` with a file-editing tool, the edit is refused. The reason names the source to edit instead. This holds in Claude Code, VS Code, the Copilot CLI and the Copilot cloud agent.
2. When an agent edits a Markdown file under `skills/` or `references/`, `scripts/directory-scan.sh` runs on that file. The agent sees any findings straight away. Same four tools.
3. Two skills that only a person starts: `/release` and `/directory-probe`.
4. A read-only `command-fact-checker` agent. It checks commands, flags, fields and versions in a change against official docs.
5. The fact-checker can use Context7 for docs lookups when the person has it set up.
6. Everything is committed, so every contributor gets it without setup.

## Non-goals

- **Shell writes to the generated folders.** `sed -i`, `cp` and the build scripts are not blocked, because the build scripts have to write there. CI's `tests/plugin-folder.sh --strict` and `tests/directory-plugins.sh --strict` already catch hand edits.
- **New patterns in `directory-scan.sh`.** The 2.0.4 probes showed that the portal's labels depend on context, not keywords: the same sentence passed in one file and was flagged in another. A keyword list would mostly add false findings. If wanted, that is a separate change.
- **Running the build's directory checks on edit.** `scripts/build-directory-plugins.sh` checks for `gh` subcommands, registry values and GitHub links. Running those on edit would be a follow-up.
- **Checks on native Windows.** Hook scripts are bash, and Windows contributors use WSL, as `install.sh` already requires. On native Windows, the Copilot tools run no checks. They must still never block an edit: see "Failing safe".
- **Cursor and Codex.**
- **Anything users of the plugins see.** Nothing goes into `skills/`, `references/`, `examples/` or `plugins/`, and the builds must not pick any of it up.

## Anti-goals

These would make the change a failure even if the features worked:

- **A hook that breaks normal work.** Copilot denies a tool call when its hook crashes or exits non-zero. A hook that fails on a missing `jq` would block every edit. Every hook must step aside on its own errors.
- **A hook that approves anything.** The hooks only deny, or stay silent. An explicit allow would skip the person's own permission prompts.
- **The same message twice in one tool, where it can be avoided.** Copilot reads both wiring files described below, so each hook should run once per tool call. If a tool gives no reliable way to tell the two wirings apart, a duplicate message is acceptable: it costs some noise and blocks nothing.
- **Sending repository content to an outside service.** Context7 gets only library names and questions, and only when a person has set it up.

## Facts this design depends on

Checked on 2026-12-13 against the official docs:

| | Claude Code | VS Code (Copilot harness) | Copilot CLI | Copilot cloud agent |
|---|---|---|---|---|
| Hook files read | `.claude/settings.json`, `.claude/settings.local.json` | `.github/hooks/*.json`, `.claude/settings.json`, `.claude/settings.local.json`, `.github/copilot/settings*.json` | Same as VS Code | Only `.github/hooks/*.json`, from the default branch |
| Payload | `tool_name`, `tool_input.file_path` (absolute), `cwd`, `transcript_path` | camelCase events: `toolName`, `toolArgs`. PascalCase events (the `.claude/settings.json` format): `tool_name`, `tool_input` | Same as VS Code | camelCase: `toolName`, `toolArgs` |
| Edit tool names | `Edit`, `Write` (`MultiEdit` and `NotebookEdit` fields are not documented) | `edit`, `create`, `apply_patch`, `str_replace_editor` | Same | Same |
| Deny a call | Exit 0 with `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"…"}}` on stdout, or exit 2 with the reason on stderr. The model sees the reason. | `{"permissionDecision":"deny","permissionDecisionReason":"…"}` on stdout. A crash or non-zero exit also denies. A timeout lets the call through. | Same | Same |
| Tell the model after an edit | Exit 0 with `hookSpecificOutput.additionalContext` on stdout, or exit 2 with stderr | postToolUse `{"additionalContext":"…"}` on stdout, at most 10 KB | Same | Same |
| Shell for hook commands | bash on Linux and macOS. Not checked on Windows. | bash on Linux and macOS. On Windows, an entry's `powershell` field, or `command` if there is none. The shell that runs `command` on Windows isn't documented. | Same | bash only |
| Skill folders | `.claude/skills/` only. Symlinks are followed. | `.github/skills/` is documented. `.claude/skills/` and `.agents/skills/` are read through a deprecated default (see "Risks"). A skill in two folders is listed twice. | All three. The first one found wins. | All three |
| Agent folders | `.claude/agents/` | `.github/agents/`, `.claude/agents/` (Claude format accepted) | `.github/agents/`, `.claude/agents/` | `.github/agents/` only. The `web` tools don't work there. |
| MCP | `.mcp.json` (asks before first use) | `.mcp.json`, user config | `~/.copilot/mcp-config.json`, `.mcp.json` | Repository settings on GitHub.com only |

Other facts:
- Copilot's `toolArgs` can be an object or a JSON string; the docs show both.
- Copilot doesn't document the path field for `edit`, `create` and `apply_patch`.
- VS Code hooks are in preview, and need a trusted workspace and the `chat.useHooks` user setting, which is on by default.
- The repository's `renovate-gate` workflow runs the Copilot CLI in Actions, so it also loads `.github/hooks/`.

Sources:
- Claude Code: [hooks](https://code.claude.com/docs/en/hooks), [skills](https://code.claude.com/docs/en/skills), [subagents](https://code.claude.com/docs/en/sub-agents), [MCP](https://code.claude.com/docs/en/mcp), [settings](https://code.claude.com/docs/en/settings).
- Copilot: [hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference), [CLI reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-command-reference), [custom agents](https://docs.github.com/en/copilot/reference/custom-agents-configuration), [cloud agent skills](https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/add-skills).
- VS Code: [hooks](https://code.visualstudio.com/docs/agent-customization/hooks), [skills reference](https://code.visualstudio.com/docs/agents/reference/agent-skills-reference), [custom agent files](https://code.visualstudio.com/docs/agents/reference/custom-agent-file-reference).
- The repository already reads both payload formats in `examples/ai-governance/evaluate.sh`.

## Approaches

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | One set of hook scripts in `scripts/hooks/`, wired from both `.claude/settings.json` and `.github/hooks/`. Committed. | Covers all four tools, including the cloud agent. Two wiring files, and the hooks must not run twice. |
| B | Everything in `.claude/` | Fewer files, but the cloud agent gets no guard. |
| C | A git pre-commit hook plus the existing CI checks | Covers people too, but feedback comes at commit time, not at the edit. |

The maintainer chose A on 2026-12-12. The facts above change two details of A as it was first sketched:

- **Skills: one copy in `.claude/skills/`, with no `.github/skills/` copy and no links.** `.claude/skills/` is the only folder that all four tools read. A second copy would show up twice in VS Code. Copilot doesn't document whether it follows links, and links are fragile on Windows checkouts. The existing `.github/skills/code-review` stays where it is.
- **Agent: one Claude-format file in `.claude/agents/`, with no `.agent.md` copy and no test to keep two copies in sync.** Claude Code, VS Code and the Copilot CLI all read that file. The cloud agent can't fetch web pages, so a docs fact-checker can't work there.

## Design

### Files

| Path | What it is |
|---|---|
| `scripts/hooks/guard-generated.sh` | Refuses edits to the generated folders |
| `scripts/hooks/scan-on-edit.sh` | Runs `directory-scan.sh` on an edited skill or guide |
| `scripts/hooks/lib.sh` | Shared code: reading the payload, finding the paths, writing the output for each tool |
| `.claude/settings.json` | Hook wiring for Claude Code |
| `.github/hooks/platform-skills.json` | Hook wiring for the Copilot tools |
| `.claude/skills/release/SKILL.md` | `/release` |
| `.claude/skills/directory-probe/SKILL.md` | `/directory-probe` |
| `.claude/agents/command-fact-checker.md` | The fact-checker |
| `scripts/pin-release.sh` | Prepares the pin commit |
| `tests/maintainer-automations.sh`, `tests/pin-release.sh`, `tests/fixtures/hooks/*.json` | Tests and recorded payloads |
| `.gitignore` | `.claude/` becomes `.claude/*` plus `!.claude/settings.json`, `!.claude/skills/` and `!.claude/agents/`. `settings.local.json` and everything else in `.claude/` stays ignored. |
| `.github/workflows/validate.yml` | Runs the two new tests |
| `CONTRIBUTING.md`, `CLAUDE.md`, `.github/instructions/maintainer-tooling.instructions.md` | A maintainer section, a line, and a short Copilot instruction |

### Hook scripts

Both scripts take `--platform=claude` or `--platform=copilot` from the wiring file and read the payload on stdin.

**Paths in a call.** The scripts collect every file path the call touches:
- Claude Code: `tool_input.file_path`.
- Copilot: `toolArgs` (or `tool_input`), parsed first if it is a string. Read `path`, `file_path` and `filePath`, and for `apply_patch`, every file named in the patch text.

Each path is resolved against the payload's `cwd`, with `.` and `..` removed, and made relative to the repository root. Paths outside the repository are ignored.

**`guard-generated.sh`.** If any path starts with `plugins/platform-skills/` or `plugins/directory/`, the call is denied. The reason says three things:
- the folder is built by `scripts/build-plugin.sh` or `scripts/build-directory-plugins.sh`;
- edit the source in `skills/`, `references/` or `examples/` instead, and rebuild only in a release PR;
- don't reach the folder another way, such as through the shell.

Otherwise it prints nothing and exits 0. The guard stops mistakes. It is not a security boundary: an agent that runs a shell or edits the settings can get past it.

**`scan-on-edit.sh`.** For each path that matches `skills/**/*.md` or `references/**/*.md` and still exists, it runs `scripts/directory-scan.sh <path>`:
- **Exit 1:** the scanner found something. The hook reports the scanner's lines and one line on the fix, `YOUR_<NAME>` placeholders or a link to install docs, as `CLAUDE.md` says.
- **Exit 2:** the scanner itself failed. That is an internal problem: see "Failing safe".
- **Exit 0:** nothing to report, and the hook is silent.

**Output for each tool.** Every answer is one line of JSON on stdout, and the script always exits 0. Never using an exit code to deny is what lets each wiring command end in `; exit 0` (see "Wiring").

| | Deny (guard) | Report (scan) | Nothing to say |
|---|---|---|---|
| Claude Code | `hookSpecificOutput` with `hookEventName: "PreToolUse"`, `permissionDecision: "deny"` and the reason | `hookSpecificOutput` with `hookEventName: "PostToolUse"` and `additionalContext` | No output |
| Copilot | `permissionDecision: "deny"` with `permissionDecisionReason` | `additionalContext`, cut to 10 KB | No output |

No script ever prints an allow decision.

**Failing safe.** On any internal problem, the scripts print one warning line on stderr and exit 0. Problems include:
- `jq` or `git` missing;
- a payload that won't parse;
- a path the script can't resolve;
- `directory-scan.sh` exiting 2.

The wiring commands fail safe too. Each is `bash -c '<bash script>'; exit 0`:
- The bash work sits inside one single-quoted argument. Outside it there is only a command name, a quoted string, `;` and `exit 0`, which bash and PowerShell both parse.
- Inside, the script exits 0 quietly when `CLAUDE_PROJECT_DIR` is unset or the hook script is missing. Copilot on Linux and macOS therefore gets no error line on every edit.

`.github/hooks/platform-skills.json` gives every entry `"powershell": "exit 0"`. On native Windows, a PowerShell run of the `.claude/settings.json` command either fails to find `bash` or runs it on a missing path, and then `; exit 0` ends the hook. `cmd.exe` would not treat `;` as a separator. The builder checks which shell Copilot uses there (see "Left to the builder").

**Running once per call.** The Copilot tools also read `.claude/settings.json`, so the Claude wiring has to step aside there. Two layers:
1. The `.claude/settings.json` command needs `CLAUDE_PROJECT_DIR`, and exits 0 quietly without it. Claude Code sets that variable. The Copilot hooks reference doesn't mention it.
2. If Copilot does set the variable, the script checks the payload for `transcript_path`. Claude Code always sends that field, and the Copilot reference doesn't list it. Without it, the script exits 0 and leaves the call to the `.github/hooks` wiring.

If the recorded payloads show Copilot sends both, the builder looks for another field that differs in the recordings, for example Copilot's `timestamp`, and uses that. If no field is reliable, a duplicate message is accepted (see "Anti-goals") and noted in the PR.

**Override.** If the person who starts the tool sets `PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1` in its environment, the guard allows the edit. This is for a deliberate hand edit, not for agents. Agents are told not to set it.

**Time limits.** The guard gets 10 seconds and the scan 30. On a timeout, both tools let the call through.

### Wiring

`.claude/settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [{ "matcher": "Edit|Write|MultiEdit|NotebookEdit",
      "hooks": [{ "type": "command", "timeout": 10,
        "command": "bash -c 'f=\"$CLAUDE_PROJECT_DIR/scripts/hooks/guard-generated.sh\"; [ -n \"$CLAUDE_PROJECT_DIR\" ] && [ -f \"$f\" ] || exit 0; exec bash \"$f\" --platform=claude'; exit 0" }] }],
    "PostToolUse": [{ "matcher": "Edit|Write|MultiEdit",
      "hooks": [{ "type": "command", "timeout": 30,
        "command": "bash -c 'f=\"$CLAUDE_PROJECT_DIR/scripts/hooks/scan-on-edit.sh\"; [ -n \"$CLAUDE_PROJECT_DIR\" ] && [ -f \"$f\" ] || exit 0; exec bash \"$f\" --platform=claude'; exit 0" }] }]
  }
}
```

`.github/hooks/platform-skills.json`:

```json
{
  "version": 1,
  "hooks": {
    "preToolUse": [{ "type": "command", "matcher": "edit|create|apply_patch|str_replace_editor",
      "bash": "bash scripts/hooks/guard-generated.sh --platform=copilot; exit 0",
      "powershell": "exit 0", "cwd": ".", "timeoutSec": 10 }],
    "postToolUse": [{ "type": "command", "matcher": "edit|create|apply_patch|str_replace_editor",
      "bash": "bash scripts/hooks/scan-on-edit.sh --platform=copilot; exit 0",
      "powershell": "exit 0", "cwd": ".", "timeoutSec": 30 }]
  }
}
```

Both files set no permissions and change no other setting.

### `/release`

Frontmatter: `name: release`, a description, `disable-model-invocation: true` and an `argument-hint` of the version, for example `2.0.5`. All four tools accept `disable-model-invocation`. The skill walks through the release in `CONTRIBUTING.md` and stops for a yes before each outward step:

1. On a `release/<version>` branch, set the version wherever `tests/release-consistency.sh` checks it, and add the changelog section.
2. Rebuild with `scripts/build-plugin.sh`, `scripts/build-directory-plugins.sh` and `scripts/build-commands.sh`. Then run the release checks from `CLAUDE.md`: the two `--strict` folder tests, `release-consistency.sh`, `validate-skill.sh`, `scan-secrets.sh` and `handbook-consistency.sh`, plus `claude plugin validate --strict` if `claude` is installed.
3. **Stop:** commit, push and open the content PR, then wait for green CI and the maintainer's merge.
4. Run `scripts/pin-release.sh <content merge commit>`. **Stop:** push it and open the pin PR, which touches only `.claude-plugin/marketplace.json`.
5. After the pin PR merges, check that `main` is that merge commit. **Stop:** create and push the annotated `v<version>` tag, then watch `release.yml`.

Release commits carry no AI co-author trailer.

`scripts/pin-release.sh <sha>` takes the content merge commit. It:
- checks that the working tree is clean and that the commit is on `origin/main`;
- branches `release/pin-<version>` from `origin/main`;
- sets every `plugins[].source.sha` in `.claude-plugin/marketplace.json` to the commit;
- checks that only that file changed;
- commits `chore(release): pin marketplace to the <version> content merge`;
- runs `tests/marketplace-pins.sh --release HEAD`.

It never pushes.

### `/directory-probe`

Frontmatter: `name: directory-probe`, a description and `disable-model-invocation: true`. The body teaches the method from 2.0.3 and 2.0.4:

- **Probes run on the real submissions.** There are no separate test listings. To probe a plugin, the maintainer points that plugin's real submission at a probe branch in the portal, by convention `directory/<plugin>-probe`. Submission IDs are not committed.
- **So a probe version can be published or appealed.** Two hard rules follow:
  - A version that carries split copies or text still being tried is a test. It is never appealed or submitted.
  - When a round of probes ends, push the clean candidate back to the branch as a fresh commit. The version a submission is left on must always be byte-identical to a build of the sources, and that is the only kind of version that may be appealed.
- **The candidate is built outside the checkout.** Apply the fix to `skills/` or `references/` on a working branch. Then build with `scripts/build-directory-plugins.sh --out <empty temporary folder>`. `plugins/directory/` in the checkout is never rebuilt outside a release PR.
- **Build the probe commit without touching the working tree:**
  1. Point `GIT_INDEX_FILE` at a temporary file, and `git read-tree origin/main`.
  2. Replace `plugins/directory/<plugin>/` in that index with the plugin's folder from the `--out` build. Add each probe file under the same folder: probe paths such as `references/<name>-f2.md` are relative to `plugins/directory/<plugin>/`. Use `git hash-object -w` and `git update-index --cacheinfo`.
  3. `git write-tree`, then `git commit-tree -p origin/main`.
  4. Push with `--force-with-lease` to the tracked branch, after the maintainer's yes. The request for that yes names the submission and the files the version adds, and says that the push replaces the version under scan.
- **How to read a scan:**
  - Each finding lists at most five files, with one label each.
  - Files are sorted by label, then by path in ASCII order. The labels, highest first: package settings; settings, credentials, hooks or agents; shell command, variable or character code; install; download, web address or link.
  - To test several ideas in one round, add split copies such as `references/<name>-f2.md` or `skills/<skill>/zc1.md`, one section or table row in each. Keep the number of high-label files small so the five-file cap doesn't hide the answer.
- **Getting the result:** the result arrives 6 to 7 minutes after the push. The person reads the version's entry on the Versions tab and pastes the findings in. An agent with a browser tool may read it with the person's OK.
- **What the results mean:**
  - Labels depend on each file's content but not on keywords. Confirm a fix in the real file, not with grep.
  - A version whose only finding is "Earlier versions didn't pass" is clean. If it is the clean candidate, appeal it. If it carries probe copies, push the clean candidate first, wait for its result, and appeal that.
  - "Needs a person's approval" doesn't always come back the same for the same content.
- **Rules:**
  - Never push to a branch whose submission has an open appeal: a new version closes the appeal. Ask before every push whether an appeal is open.
  - Don't use the portal's "Submit latest version".
  - Fixes go into `skills/` and `references/`, and ship in a release PR. Probe branches are throwaway.
  - After the release ships, remind the maintainer to point each submission back at its usual branch.

### `command-fact-checker`

`.claude/agents/command-fact-checker.md`:
- **Frontmatter:** `name`, and a `description` that says to use it before a PR that adds or changes commands, flags, API or CRD fields, configuration keys, environment variables or version pairings.
- **Tools:** `Read, Grep, Glob, WebFetch, WebSearch`. It has no edit tool and no shell.
- **Model:** `sonnet`.
- **Input:** a pasted diff or a list of files. It has no shell, so it can't resolve a range such as `origin/main..HEAD`. In Claude Code, the calling agent passes the diff in. In VS Code and the Copilot CLI, the person names the files or pastes the diff. For a whole file, it checks only the lines that state a command, flag, field, key, variable or version.
- **Work:** pull out each claim. Check it against the vendor's docs or source at the version the file pins, never from memory.
- **Output:** one row per claim: verified, wrong (with the correct form) or not found. Each row carries the URL it used.

VS Code and the Copilot CLI read this file as it is and map the tool names to `read`, `search` and `web`.

### Context7

There is no committed `.mcp.json`. Context7 is an outside service, so turning it on is each person's choice. Committing it would make every contributor's Copilot CLI and VS Code load it.

`CONTRIBUTING.md` says how to add Context7 in each tool. The builder takes those steps from Context7's and each tool's own docs. The fact-checker uses Context7 tools when the session has them and `WebFetch` when it doesn't. If listing them would break the read-only tool list in some tool, read-only wins.

### Documentation

**`CONTRIBUTING.md` gets a "Maintainer tooling" section:**
- what runs in which tool (a short version of the facts table);
- requirements: bash, `jq` and git, with WSL on Windows;
- trust: VS Code needs a trusted workspace, and the cloud agent reads hooks from the default branch only;
- how to turn the hooks off in each tool, with the setting names taken from the docs;
- the override variable;
- the two skills and the agent;
- the Context7 setup.

**`CLAUDE.md` and `.github/instructions/maintainer-tooling.instructions.md`** (`applyTo: "**"`) each say that the guard and the scan run as hooks, that agents never set the override, and that the skills and the agent exist. Not `.github/copilot-instructions.md`: `install.sh --copilot` copies that file into users' projects.

**`CHANGELOG.md`:** no entry in this PR. The file has no Unreleased section, and nothing here reaches plugin users. The next release's section gets a line.

## Tests

`tests/maintainer-automations.sh` checks:
- **Recorded payloads** in `tests/fixtures/hooks/`, fed to both scripts with the exit code and output checked:
  - Claude `Edit` and `Write` on a generated file, on a skill with a finding, and on a clean skill;
  - Copilot `edit` and `create` with `toolArgs` as an object and as a string;
  - Copilot `apply_patch` touching a generated file;
  - a PascalCase Copilot payload without `transcript_path`, which must produce no output;
  - a path outside the repository;
  - a path with `..` that resolves into `plugins/`;
  - a scanner failure (exit 2), which must produce a warning on stderr and no report.
- **With `jq` removed from `PATH`,** both scripts exit 0 and print one warning.
- **The wiring:**
  - both files parse;
  - every command names a script that exists;
  - the `.claude/settings.json` commands exit 0 with no output on stdout or stderr when `CLAUDE_PROJECT_DIR` is unset, when the script is missing, and when run from a subfolder;
  - every wiring command also exits 0 under `pwsh -NoProfile -Command`, with no output on stdout. The GitHub-hosted Ubuntu runners ship PowerShell; skip this check with a notice where `pwsh` is missing.
- **Skill and agent files:**
  - `name` matches the folder and uses lowercase letters and hyphens;
  - both skills set `disable-model-invocation: true`;
  - the agent's tools include no edit or shell tool.
- **Builds:** nothing from `.claude/` appears in `plugins/` or `COMMANDS.md`.

`tests/pin-release.sh` runs the pin script in a temporary clone. It covers a correct pin, a dirty tree, and a commit that isn't on `origin/main`.

`validate.yml` runs both tests. The existing shellcheck job covers the new scripts.

## Left to the builder

- **The exact path fields for Copilot's `edit`, `create` and `apply_patch`.** Capture real payloads first, with a hook that only logs, in VS Code and the Copilot CLI. Save them, with any token or personal value removed, as the test fixtures, and parse what they show.
- **The exact Claude Code JSON keys for the deny and for the PostToolUse context.** Take them from the [hooks reference](https://code.claude.com/docs/en/hooks), and check each in a real session.
- **Whether `model: sonnet` and the Context7 tool names load cleanly in VS Code and the Copilot CLI.** Drop whatever breaks loading.
- **Whether `/release` clashes with a built-in command in any of the tools.** If it does, rename it `platform-release`.
- **Which shell Copilot uses for a `command` on native Windows.** If it is PowerShell, the wiring above is safe. If it is `cmd.exe`, find a form that every shell parses. If there is none, say so in `CONTRIBUTING.md`, and tell native-Windows Copilot users to turn repository hooks off.
- The wording of the skills and of `CONTRIBUTING.md`, and how the tests are structured.

## Settled during the build

Checked against the official docs on 2026-12-13:

- **Windows shell:** Copilot copies a hook's `command` to its `powershell` field when that is absent, so it runs in PowerShell, never `cmd.exe`. Claude Code runs hooks in Git Bash, or in PowerShell when Git Bash is missing. The `; exit 0` wiring holds in both. CI runs the PowerShell check.
- **`/release`:** none of the tools has a built-in `/release`. The nearest is `/changelog`, alias `/release-notes`. The name stays.
- **Context7 in the agent:** the agent lists `mcp__context7__resolve-library-id` and `mcp__context7__query-docs` for Claude Code, and `context7/*` for VS Code and the Copilot CLI, each for a server named `context7`. The Copilot CLI documents the `<server>/<tool>` form and ignores names it doesn't recognise. VS Code documents `<server name>/*` and ignores tools it doesn't have. The Copilot CLI's Context7 plugin names its server `context7`. VS Code's Context7 extension may register a different name, so CONTRIBUTING has the person check the tool completions. Claude Code launched the agent with all three entries unresolved, and its debug log showed no warning about them.
- **Turning hooks off:** `disableAllHooks` in `.claude/settings.local.json` (Claude Code), `chat.useHooks` in User settings (VS Code), and `disableAllHooks` in a repository settings file or in `.github/hooks/platform-skills.json` (Copilot CLI and cloud agent, for everyone). See `CONTRIBUTING.md`.
- **A repository reached through a symlink:** a path is matched against the root as the hook sees it, the root's physical path, and the physical path of the nearest existing folder.
- **Which calls count:** only the edit tools, even under a wiring without a matcher. `str_replace_editor`'s `view` is a read. Patch headers count only in `apply_patch`, so a file whose text shows a patch isn't taken for one.

Still open, and on the PR's checklist:

- **Real Copilot payloads.** The Copilot fixtures in `tests/fixtures/hooks/` follow the docs and were written by hand. Nothing has been recorded from VS Code or the Copilot CLI yet. If a field name differs, the guard and the scan do nothing in those tools: they fail open.
- **Duplicate runs.** Whether Copilot sends `transcript_path` when it runs the `.claude/settings.json` wiring is unchecked.

## Calls made after the design review

A reviewer read this design as its builder would. These answers to their questions are the author's calls, and the maintainer can overrule any of them:

- **Probes:** they run on the real submissions, so the version left on a branch must always be a clean build. The candidate is built with `--out`. See `/directory-probe`.
- **Native Windows:** it gets no checks and is never blocked. JSON output with exit 0, plus wiring commands that end in `; exit 0`, keep the commands harmless under PowerShell.
- **The fact-checker:** it takes a pasted diff or a list of files, not a range, so it can stay without a shell.
- **Duplicates:** a duplicate message is avoided where a payload field allows it, and accepted where none does.

## Risks

- **Copilot hooks are in preview,** and the payload format can change. The recorded fixtures and the fail-safe rule limit the damage to a missing check, never a blocked edit.
- **VS Code finds `.claude/skills/` through a default that is deprecated** (`chat.agentSkillsLocations`). If VS Code stops reading it, the skills disappear from VS Code but stay in the other tools. The fix would be a copy in `.github/skills/`.
- **Native Windows with Copilot is the one case where a hook could block edits.** That happens if Copilot runs `command` through a shell where `; exit 0` doesn't work. It affects only Copilot on native Windows, not WSL. The builder's check above settles it.
- **`renovate-gate` will load the hooks.** It doesn't edit generated files, so the expected effect is none. Check the first run after merge.

## Rollout

1. This PR holds the design first. After approval, the plan goes into `docs/plans/`, and the build follows on the same branch.
2. Merge when CI is green and the maintainer agrees. This PR is independent of the 2.0.4 release PR (#321). Whichever merges second gets rebased.
3. Before merge, do one manual check each in Claude Code, VS Code (Copilot harness) and the Copilot CLI:
   - an edit under `plugins/` is refused with the reason;
   - an edit that adds `$GITHUB_TOKEN` to a skill shows the scan finding;
   - `/release` and `/directory-probe` show in the `/` menu;
   - the fact-checker is listed.

   Record the results in the PR.
4. After merge, the cloud agent and `renovate-gate` pick up the hooks from `main`. Check that the next run of each loads them without errors.
