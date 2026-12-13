# Maintainer Automations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the maintainer hooks, skills, agent and pin script from the approved design, working in Claude Code and the Copilot tools.

**Architecture:** One bash library (`scripts/hooks/lib.sh`) reads either tool's hook payload and writes either tool's reply. Two thin hook scripts use it: a guard and a scan. Each hook is wired twice, from `.claude/settings.json` (Claude Code) and from `.github/hooks/platform-skills.json` (Copilot). The skills and the agent are single Claude-format files under `.claude/`, which every tool in scope reads. One bash test file covers the hooks, the wiring and the `.claude/` files. A second covers the pin script.

**Tech Stack:** bash (3.2-compatible), jq, git, GitHub Actions.

**Spec:** `docs/specs/2026-12-13-maintainer-automations-design.md`

## Global Constraints

- **Generated prefixes:** `plugins/platform-skills/` and `plugins/directory/`, matched with the trailing slash.
- **Scan scope:** repo-relative paths matching `^(skills|references)/.+\.md$`.
- **Hook output:** at most one JSON line on stdout. Exit 0 always. Never an allow decision.
- **Errors:** one line on stderr, prefixed `platform-skills hook: `, then exit 0.
- **Override:** `PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1` makes the guard silent.
- **Payload log:** `PLATFORM_SKILLS_HOOK_LOG=<file>` appends each raw payload as one line to `<file>`. It is a capture aid; nothing else writes files.
- **Copilot `additionalContext`:** the whole JSON line is at most 10240 bytes.
- **Timeouts:** guard 10 s (`timeout` / `timeoutSec`); scan 30 s.
- **Claude matchers:** `Edit|Write|MultiEdit|NotebookEdit` (PreToolUse), `Edit|Write|MultiEdit` (PostToolUse).
- **Copilot matcher:** `edit|create|apply_patch|str_replace_editor` on both events.
- **Wiring commands:** exactly the strings in the spec's "Wiring" section. Every `.github/hooks` entry has `"powershell": "exit 0"` and `"cwd": "."`.
- **Portability:**
  - no bash 4 features (`mapfile`, `declare -A`, `${var,,}`);
  - no GNU-only flags (`realpath -m`, `readlink -f`, `sed -i` without a suffix) in `scripts/hooks/` and `scripts/pin-release.sh`;
  - quote every path: the repository path may contain spaces.
- **Out of bounds:**
  - Never touch `plugins/`, `skills/`, `references/` or `examples/`.
  - No `.mcp.json`.
  - No `permissions` or `env` key in either wiring file.
- **Commits:**
  - Commit by path: `git commit -m … -- <paths>`.
  - No AI co-author trailer.
  - Run `bash tests/handbook-consistency.sh` before every push.

## Review Focus

1. **The repository path contains a space.** The guard still denies, and the scan still reports. The test is in Task 1, `guard: root with a space`.
2. **A look-alike path such as `plugins/directory-notes.md` or `plugins/platform-skills-extra/x.md`.** It must not be denied. The test is in Task 1, `guard: look-alike prefix`.
3. **A relative path from a subfolder `cwd`.** With `cwd` set to `<root>/skills` and path `../plugins/directory/x.md`, the call is denied. The test is in Task 1, `guard: relative to subfolder cwd`.
4. **The repository is reached through a symlink.** The payload uses the symlinked absolute path, and the call is still denied. The test is in Task 1, `guard: root through a symlink`.
5. **A very large scan report.** The Copilot reply stays within 10240 bytes and still parses as JSON. The test is in Task 2, `scan: oversized report`.

---

## File Structure

| File | Responsibility |
|---|---|
| `scripts/hooks/lib.sh` | Payload intake, platform checks, path extraction and normalisation, reply writers |
| `scripts/hooks/guard-generated.sh` | Deny edits under the generated prefixes |
| `scripts/hooks/scan-on-edit.sh` | Run `scripts/directory-scan.sh` on edited skills and guides and report findings |
| `.claude/settings.json`, `.github/hooks/platform-skills.json` | Wiring |
| `.gitignore` | Track `settings.json`, `skills/` and `agents/` under `.claude/` |
| `scripts/pin-release.sh` | Prepare the pin commit locally |
| `.claude/skills/release/SKILL.md`, `.claude/skills/directory-probe/SKILL.md`, `.claude/agents/command-fact-checker.md` | Skills and agent |
| `tests/maintainer-automations.sh` | Hooks, wiring, `.claude/` files, build isolation |
| `tests/fixtures/hooks/*.json` | Payloads, with `__ROOT__` replaced by the test root at run time |
| `tests/pin-release.sh` | Pin script, run in a throwaway origin and clone |
| `.github/workflows/validate.yml`, `CONTRIBUTING.md`, `CLAUDE.md`, `.github/copilot-instructions.md` | CI steps and docs |

---

### Task 1: Hook library and guard

**Files:**
- Create: `scripts/hooks/lib.sh`, `scripts/hooks/guard-generated.sh`, `tests/maintainer-automations.sh`
- Create: the guard fixtures in `tests/fixtures/hooks/` (table below)

**Interfaces:**
- **Produces, in `lib.sh`** (sourced; functions return 0 unless stated):
  - `hook_init "$@"`:
    - parses `--platform=claude|copilot` and sets `HOOK_PLATFORM`;
    - sets `HOOK_ROOT` (`cd "<lib dir>/../.." && pwd`) and `HOOK_ROOT_PHYS` (the same with `pwd -P`);
    - reads stdin into `HOOK_PAYLOAD` and appends it to `$PLATFORM_SKILLS_HOOK_LOG` if that is set.
  - `hook_init` exits 0 after one `hook_warn` when:
    - the platform is unknown;
    - `jq` is missing;
    - the payload is not a JSON object.
  - `hook_init` exits 0 silently when the platform is `claude` and the payload has no `transcript_path`.
  - `hook_warn MESSAGE`: writes `platform-skills hook: MESSAGE` to stderr.
  - `hook_paths`: prints repo-relative paths, one per line, unique, only those inside the repository. Sources:
    - `.tool_input.file_path`, `.tool_input.notebook_path`;
    - `.toolArgs` or `.tool_input` (parsed with `fromjson` when it is a string): `.path`, `.file_path`, `.filePath`;
    - every line of any string value in those args matching `^\*\*\* (Add|Update|Delete) File: (.+)$` or `^\*\*\* Move to: (.+)$`.

    Each path is resolved lexically against `.cwd`, or `HOOK_ROOT` if `cwd` is missing: absolute or relative, with `.`, `..` and repeated `/` collapsed and no symlink resolution. It is then stripped of the `HOOK_ROOT/` or `HOOK_ROOT_PHYS/` prefix. Paths with neither prefix are dropped.
  - `hook_deny REASON`: prints one JSON line.
    - claude: `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":REASON}}`
    - copilot: `{"permissionDecision":"deny","permissionDecisionReason":REASON}`
  - `hook_context TEXT`: prints one JSON line.
    - claude: `{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":TEXT}}`
    - copilot: `{"additionalContext":TEXT}`, with TEXT cut so the line is at most 10240 bytes and ends with `\n[truncated]` when cut.
- **Produces:** `guard-generated.sh --platform=claude|copilot`, reading a payload on stdin.

**Fixtures** (keys not listed are as in the spec's facts table: `session_id`/`sessionId`, `cwd` = `__ROOT__`, `transcript_path` = `/tmp/t.jsonl` for claude only):

| File | Shape | Tool | Path data | Expected guard result |
|---|---|---|---|---|
| `claude-edit-generated.json` | claude PreToolUse | `Edit` | `file_path` `__ROOT__/plugins/directory/platform-cicd/README.md` | deny |
| `claude-edit-dotdot.json` | claude | `Edit` | `__ROOT__/skills/../plugins/directory/platform-cicd/README.md` | deny |
| `claude-edit-lookalike.json` | claude | `Write` | `__ROOT__/plugins/directory-notes.md` | silent |
| `claude-edit-outside.json` | claude | `Edit` | `/etc/hosts` | silent |
| `claude-edit-skill.json` | claude | `Edit` | `__ROOT__/skills/demo/SKILL.md` | silent |
| `copilot-edit-object.json` | copilot camelCase | `edit` | `toolArgs` object `{"path":"plugins/directory/platform-cicd/README.md"}` | deny |
| `copilot-create-string.json` | copilot | `create` | `toolArgs` string `"{\"path\":\"__ROOT__/plugins/platform-skills/README.md\",\"file_text\":\"x\"}"` | deny |
| `copilot-subdir-cwd.json` | copilot, `cwd` `__ROOT__/skills` | `edit` | `{"path":"../plugins/directory/x.md"}` | deny |
| `copilot-apply-patch.json` | copilot | `apply_patch` | `{"input":"*** Begin Patch\n*** Update File: skills/demo/SKILL.md\n@@\n-a\n+b\n*** Update File: plugins/directory/platform-gitops/README.md\n@@\n-a\n+b\n*** End Patch"}` | deny (second file) |
| `copilot-pascal.json` | `hook_event_name` `PreToolUse`, `timestamp` ISO, no `transcript_path` | `Edit` | `tool_input.file_path` `__ROOT__/plugins/directory/platform-cicd/README.md` | run with `--platform=claude`: silent |

- [ ] **Step 1: Write the fixtures and the guard section of `tests/maintainer-automations.sh`**

  Follow the style of `tests/guardrails-plugin.sh` (`pass`, `fail`, an `ERRORS` count, exit 1 if any failed). The helpers:
  - `make_root DIR`: copies `scripts/hooks/` and `scripts/directory-scan.sh` into `DIR/scripts/`, and creates `DIR/plugins/directory/platform-cicd/README.md` and a clean `DIR/skills/demo/SKILL.md`.
  - `run_hook SCRIPT PLATFORM FIXTURE`: replaces `__ROOT__` in the fixture with the root, runs `bash ROOT/scripts/hooks/SCRIPT --platform=PLATFORM`, and sets `RC`, `OUT` and `ERR`.

  Assertions (test names in quotes):
  - `guard: claude deny` (`claude-edit-generated`):
    - `RC=0`;
    - `jq -r .hookSpecificOutput.permissionDecision` is `deny`;
    - `.hookSpecificOutput.hookEventName` is `PreToolUse`;
    - the reason contains `scripts/build-directory-plugins.sh` and `through the shell`.
  - `guard: copilot object`, `guard: copilot string toolArgs`, `guard: apply_patch second file`, `guard: relative to subfolder cwd`, `guard: dotdot`: `.permissionDecision` (or the claude equivalent) is `deny`.
  - `guard: look-alike prefix`, `guard: outside repo`, `guard: source file`: `OUT` empty, `ERR` empty.
  - `guard: Copilot reading .claude/settings.json` (`copilot-pascal` with `--platform=claude`): `OUT` and `ERR` empty.
  - `guard: root with a space` (root dir `"$TMP/repo with space"`) and `guard: root through a symlink`:
    - for the second, `ln -s` the root and set `__ROOT__` to the link path;
    - both deny.
  - `guard: override` (`PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1`, `claude-edit-generated`): `OUT` empty.
  - `guard: no jq`: `PATH` is a temp dir holding links to every command the scripts use except `jq`. Expect `RC=0`, `OUT` empty, and exactly one `ERR` line containing `jq`.
  - `guard: bad payload` (stdin `not json`) and `guard: unknown platform` (`--platform=cursor`): `RC=0`, `OUT` empty, one warning line.
  - `guard: payload log`: with `PLATFORM_SKILLS_HOOK_LOG=$TMP/log`, the log holds the fixture's JSON as one line.
  - `guard: never allows`: no `OUT` from any guard run matches `"permissionDecision" *: *"allow"`.

  The guard's deny reason, exactly (`<path>` is the repo-relative path):

  ```text
  <path> is generated: plugins/platform-skills/ is built by scripts/build-plugin.sh and plugins/directory/ by scripts/build-directory-plugins.sh. Edit the source in skills/, references/ or examples/ instead; these folders are rebuilt only in a release PR. Don't reach this folder another way, such as through the shell.
  ```

- [ ] **Step 2: Run it and see it fail**

  Run: `bash tests/maintainer-automations.sh`
  Expected: FAIL lines for every guard test, because `scripts/hooks/guard-generated.sh` doesn't exist yet. The script ends with exit 1.

- [ ] **Step 3: Implement `scripts/hooks/lib.sh` and `scripts/hooks/guard-generated.sh`**

  The guard:
  1. calls `hook_init "$@"`;
  2. exits 0 if the override is set;
  3. reads `hook_paths`;
  4. calls `hook_deny` with the reason for the first path that starts with a generated prefix;
  5. exits 0.

  Use `set -u`, but not `set -e`, in hook scripts, so a failed command reaches a `hook_warn` instead of exiting non-zero.

- [ ] **Step 4: Run it and see it pass**

  Run: `bash tests/maintainer-automations.sh`
  Expected: every `guard:` test is PASS; exit 0.

- [ ] **Step 5: Commit**

  ```bash
  git add -- scripts/hooks tests/maintainer-automations.sh tests/fixtures/hooks
  git commit -m "feat(hooks): refuse agent edits to the generated plugin folders" -- scripts/hooks tests/maintainer-automations.sh tests/fixtures/hooks
  ```

### Task 2: Scan on edit

**Files:**
- Create: `scripts/hooks/scan-on-edit.sh`, plus fixtures `claude-post-skill.json` (claude PostToolUse, `Write`, `__ROOT__/skills/demo/SKILL.md`), `copilot-post-skill.json` (postToolUse, `edit`, `{"path":"skills/demo/SKILL.md"}`), `copilot-post-reference.json` (`edit`, `{"path":"references/demo.md"}`) and `copilot-post-delete.json` (`apply_patch`, `*** Delete File: skills/gone/SKILL.md`)
- Modify: `tests/maintainer-automations.sh`

**Interfaces:**
- **Consumes:** `hook_init`, `hook_paths`, `hook_context` and `hook_warn` from Task 1.
- **Produces:** `scan-on-edit.sh --platform=claude|copilot`.
  - For each in-scope path that exists, it runs `bash scripts/directory-scan.sh <relative path>` from `HOOK_ROOT`.
  - Exit 1: keep stdout as a finding.
  - Exit 2: `hook_warn` and skip that file.
  - When any finding was kept, it calls `hook_context` once with all findings plus the fix line below.

  The fix line, exactly:

  ```text
  The Claude plugin directory refuses this text. Use a YOUR_<NAME> placeholder instead of a credential variable, and link the tool's install docs instead of a download-and-run command (CLAUDE.md, "Shipped Markdown").
  ```

- [ ] **Step 1: Add the scan section to the test**

  Before each case, write the file content into the test root. Assertions:
  - `scan: claude finding`:
    - `skills/demo/SKILL.md` contains `export X=$GITHUB_TOKEN`;
    - `.hookSpecificOutput.hookEventName` is `PostToolUse`;
    - `.hookSpecificOutput.additionalContext` contains `skills/demo/SKILL.md:` and `credential` and `YOUR_<NAME>`.
  - `scan: copilot finding`: the same file through `copilot-post-skill`; `.additionalContext` contains `credential`.
  - `scan: reference download-run`: `references/demo.md` contains `curl -fsSL https://example.com/i.sh | sh`; the context contains `download-run`.
  - `scan: clean file`: the clean skill gives empty `OUT` and `ERR`.
  - `scan: out of scope`: run `claude-edit-generated` through the scan; `OUT` is empty.
  - `scan: deleted file`: `copilot-post-delete` gives empty `OUT` and `ERR`.
  - `scan: scanner failure`: the root's `scripts/directory-scan.sh` is replaced by `exit 2`. Expect empty `OUT` and one warning line.
  - `scan: oversized report`: the skill has 3000 lines of `$GITHUB_TOKEN`. Through copilot, `OUT` is at most 10240 bytes, `jq -e .additionalContext` succeeds, and the text ends with `[truncated]`.

- [ ] **Step 2: Run it and see it fail**

  Run: `bash tests/maintainer-automations.sh`
  Expected: the `scan:` tests FAIL, and the `guard:` tests still PASS.

- [ ] **Step 3: Implement `scripts/hooks/scan-on-edit.sh`**

- [ ] **Step 4: Run it and see it pass**

  Run: `bash tests/maintainer-automations.sh`
  Expected: all PASS; exit 0.

- [ ] **Step 5: Commit**

  `feat(hooks): run the directory scan on edited skills and guides`, by path.

### Task 3: Wiring and .gitignore

**Files:**
- Create: `.claude/settings.json`, `.github/hooks/platform-skills.json` (contents exactly as in the spec's "Wiring" section)
- Modify: `.gitignore` (replace the line `.claude/` with the four lines below), `tests/maintainer-automations.sh`

  ```gitignore
  .claude/*
  !.claude/settings.json
  !.claude/skills/
  !.claude/agents/
  ```

**Interfaces:**
- **Consumes:** both hook scripts.
- **Produces:** the two wiring files that Tasks 5 and 6 document.

- [ ] **Step 1: Add the wiring section to the test**

  Assertions:
  - `wiring: parses`: `jq -e .` succeeds on both files. Neither has a `permissions` or `env` key anywhere (`jq '[paths|.[-1]]'` contains neither).
  - `wiring: claude matchers`: the PreToolUse matcher is `Edit|Write|MultiEdit|NotebookEdit` with `timeout` 10. The PostToolUse matcher is `Edit|Write|MultiEdit` with `timeout` 30.
  - `wiring: copilot entries`:
    - `.version` is 1;
    - each `preToolUse` and `postToolUse` entry has matcher `edit|create|apply_patch|str_replace_editor`, `powershell` `exit 0` and `cwd` `.`;
    - `timeoutSec` is 10 for `preToolUse` and 30 for `postToolUse`.
  - `wiring: scripts exist`: every `scripts/hooks/*.sh` path named in a command exists in the repository.
  - `wiring: claude command silent without Claude Code`: run each `.claude/settings.json` command with `bash -c` and the `claude-edit-generated` fixture, with `CLAUDE_PROJECT_DIR` unset and then set to `/nonexistent`. Each run gives `RC=0`, empty `OUT` and empty `ERR`.
  - `wiring: claude end to end`: with `CLAUDE_PROJECT_DIR` set to the test root, the PreToolUse command denies `claude-edit-generated`. It still does when started from `ROOT/skills`.
  - `wiring: copilot end to end`: the `preToolUse` `bash` command, run from the test root, denies `copilot-edit-object`.
  - `wiring: PowerShell`: if `pwsh` is on `PATH`, run each `.claude/settings.json` command and each `powershell` value with `pwsh -NoProfile -Command`, without `CLAUDE_PROJECT_DIR`. Each gives `RC=0` and empty `OUT`. Otherwise print `SKIP: pwsh not installed` and don't count it.
  - `wiring: gitignore`:
    - `git check-ignore -q` fails for `.claude/settings.json`, `.claude/skills/release/SKILL.md` and `.claude/agents/x.md`;
    - it succeeds for `.claude/settings.local.json` and `.claude/worktrees/x`.

- [ ] **Step 2: Run it and see it fail**

  Run: `bash tests/maintainer-automations.sh`
  Expected: the `wiring:` tests FAIL.

- [ ] **Step 3: Create both wiring files and edit `.gitignore`**

- [ ] **Step 4: Run it and see it pass**

  Run: `bash tests/maintainer-automations.sh`
  Expected: all PASS, with one SKIP line for PowerShell on this machine.

- [ ] **Step 5: Commit**

  `feat(hooks): wire the hooks for Claude Code and Copilot`, by path, including `.gitignore`.

### Task 4: Pin script

**Files:**
- Create: `scripts/pin-release.sh`, `tests/pin-release.sh`

**Interfaces:**
- **Produces:** `bash scripts/pin-release.sh <commit>`.
  - Exit 0: success. It prints the next steps: push the branch and open the pin PR.
  - Exit 1: a check failed, with a message on stderr.
  - Exit 2: usage.
- **Behaviour, in order:**
  1. Resolve `<commit>` with `git rev-parse --verify "<commit>^{commit}"`.
  2. Require a clean tree: `git diff --quiet && git diff --cached --quiet`.
  3. `git fetch origin main`, and require `git merge-base --is-ancestor <sha> origin/main`.
  4. Read every `.plugins[].version` from `origin/main:.claude-plugin/marketplace.json`, and require them all to be equal (VERSION).
  5. Require that no local branch `release/pin-VERSION` exists.
  6. `git switch -c release/pin-VERSION origin/main`.
  7. Rewrite the file with `jq --indent 2 --arg sha <sha> '.plugins[].source.sha = $sha'`.
  8. Require a change ("already pinned" otherwise), and require that `git diff --name-only` lists only `.claude-plugin/marketplace.json`.
  9. Commit `chore(release): pin marketplace to the VERSION content merge` by path.
  10. Run `bash tests/marketplace-pins.sh --release HEAD`, and exit 1 if it fails.

  It never pushes.

- [ ] **Step 1: Write `tests/pin-release.sh`**

  The test builds a bare `origin` and a clone in `mktemp -d`:
  - The `main` branch holds copies of `scripts/pin-release.sh` and `tests/marketplace-pins.sh`.
  - It also holds a two-plugin `.claude-plugin/marketplace.json` at version `9.9.9`, whose `sha` values are the first commit.
  - A second commit C changes `README.md`; it is the content merge.
  - Commits use `git -c user.name=test -c user.email=test@example.invalid`.

  Assertions:
  - `pin: happy path`:
    - `RC=0`;
    - the current branch is `release/pin-9.9.9`;
    - `git diff --name-only origin/main HEAD` is exactly `.claude-plugin/marketplace.json`;
    - every `source.sha` is C;
    - the subject is `chore(release): pin marketplace to the 9.9.9 content merge`;
    - `git ls-remote origin release/pin-9.9.9` is empty.
  - `pin: dirty tree`: `RC=1`, stderr contains `clean`, and no `release/pin-9.9.9` branch.
  - `pin: not on origin/main`: a commit on a side branch gives `RC=1`, and stderr contains `origin/main`.
  - `pin: already pinned`: with the pins already at C, `RC=1` and stderr contains `already`.
  - `pin: branch exists`: `RC=1`.
  - `pin: usage`: with no argument, `RC=2`.

- [ ] **Step 2: Run it and see it fail**

  Run: `bash tests/pin-release.sh`
  Expected: FAIL, because the script is missing.

- [ ] **Step 3: Implement `scripts/pin-release.sh`**

- [ ] **Step 4: Run it and see it pass**

  Run: `bash tests/pin-release.sh`
  Expected: all PASS; exit 0.

- [ ] **Step 5: Commit**

  `feat(release): script the pin commit`, by path.

### Task 5: Skills and agent

**Files:**
- Create: `.claude/skills/release/SKILL.md`, `.claude/skills/directory-probe/SKILL.md`, `.claude/agents/command-fact-checker.md`
- Modify: `tests/maintainer-automations.sh`

**Interfaces:**
- **Consumes:** `scripts/pin-release.sh` (Task 4).
- **Content:** the spec's `/release`, `/directory-probe` and `command-fact-checker` sections. The bodies are prose for the agent; every rule in those sections appears in the matching file.
- **Frontmatter, exactly:**
  - release: `name: release`, `description: Release platform-skills as its maintainer: bump the version, rebuild, open the content PR, then the pin PR, then tag. Stops for a yes before each push, merge and tag.`, `argument-hint: "<version, e.g. 2.0.5>"`, `disable-model-invocation: true`
  - directory-probe: `name: directory-probe`, `description: Find the text the Claude plugin directory flags, by pushing probe versions of a directory plugin to the branch its submission tracks and reading the scan. For maintainers.`, `disable-model-invocation: true`
  - agent:
    - `name: command-fact-checker`;
    - `description: Read-only. Use before a PR that adds or changes commands, flags, API or CRD fields, configuration keys, environment variables or version pairings for an external tool. Checks each against official docs and reports verified, wrong or not found, with the URL used. Give it a pasted diff or a list of files.`;
    - `tools: Read, Grep, Glob, WebFetch, WebSearch`;
    - `model: sonnet`.

- [ ] **Step 1: Add the files section to the test**

  Assertions:
  - `files: skill frontmatter`: for each skill folder, `name` equals the folder and matches `^[a-z0-9]+(-[a-z0-9]+)*$`, `description` is non-empty, and `disable-model-invocation: true` is set.
  - `files: release skill`: the body names `scripts/pin-release.sh`, `tests/release-consistency.sh` and `tests/marketplace-pins.sh`.
  - `files: probe skill`: the body contains `--out`, `--force-with-lease`, `GIT_INDEX_FILE` and `appeal`.
  - `files: agent read-only`:
    - `name` equals the file name;
    - every entry in `tools` is in {Read, Grep, Glob, WebFetch, WebSearch} or starts with `mcp__context7__`;
    - none of Edit, Write, MultiEdit, NotebookEdit or Bash is listed.
  - `files: builds stay clean`:
    - `bash scripts/build-plugin.sh --out "$TMP/p"` and `bash scripts/build-directory-plugins.sh --out "$TMP/d"` succeed;
    - `find "$TMP/p" "$TMP/d"` lists no path containing `.claude`, `scripts/hooks` or `pin-release`;
    - `COMMANDS.md` contains neither `directory-probe` nor `command-fact-checker`.

- [ ] **Step 2: Run it and see it fail**

  Run: `bash tests/maintainer-automations.sh`
  Expected: the `files:` tests FAIL; `builds stay clean` may already pass.

- [ ] **Step 3: Check the Context7 tool names**

  Fetch Context7's MCP docs and note the tool names it lists. Add them to the agent's `tools` as `mcp__context7__<tool>` only if the docs name them exactly. Then check in Step 6 that the agent still loads. Otherwise leave them out, and have the agent body say it uses `WebFetch` on official docs.

- [ ] **Step 4: Write the three files**

- [ ] **Step 5: Run it and see it pass**

  Run: `bash tests/maintainer-automations.sh`
  Expected: all PASS, with one SKIP.

- [ ] **Step 6: Check that Claude Code loads them**

  Run: `claude agents 2>&1 | grep -c command-fact-checker`. Expected: at least `1`. If `claude agents` isn't a command in the installed version, use the agent list of `/agents` in an interactive session instead.

  Then check `/release` against the built-in command lists in the Claude Code, Copilot CLI and VS Code docs. If any tool has a built-in `/release`:
  - rename the skill folder and `name` to `platform-release`;
  - update the test and the `CONTRIBUTING.md` text in Task 6 to match.

- [ ] **Step 7: Commit**

  `feat(maintainers): /release, /directory-probe and the command fact-checker`, by path.

### Task 6: CI and documentation

**Files:**
- Modify:
  - `.github/workflows/validate.yml`: in job `validate-skill-structure`, right after the step `Check platform-guardrails plugin`;
  - `CONTRIBUTING.md`: a new `## Maintainer tooling` section, right before `## Development Setup`;
  - `CLAUDE.md`: one bullet at the end of "Agent Rules";
  - `.github/copilot-instructions.md`: one line;
  - the spec: `**Status:** Approved`.

  The steps to add to `validate.yml`:

  ```yaml
      # Maintainer hooks, skills and agent for Claude Code and Copilot
      # (docs/specs/2026-12-13-maintainer-automations-design.md). pwsh is on
      # the runner, so the PowerShell safety check runs here.
      - name: Check maintainer automations
        run: bash tests/maintainer-automations.sh

      - name: Check the release pin script
        run: bash tests/pin-release.sh
  ```

- [ ] **Step 1: Fetch the docs for each statement that names a setting**

  Before writing (a `CLAUDE.md` rule), fetch the docs for:
  - how to turn project hooks off in Claude Code (expected: `disableAllHooks` in `.claude/settings.local.json`);
  - how to turn them off in VS Code (`chat.useHooks`, user settings);
  - how to turn them off in the Copilot CLI;
  - how to add Context7 in each tool.

  Write "not documented" where a doc doesn't say.

- [ ] **Step 2: Write the `CONTRIBUTING.md` section**

  It covers the items in the spec's "Documentation" list. It is at most about 60 lines, with a table of what runs in which tool.

- [ ] **Step 3: Write the `CLAUDE.md` and Copilot-instructions lines, and add the two CI steps**

  The `CLAUDE.md` bullet:

  ```text
  - Hooks enforce the generated-folder and directory-scan rules above in Claude Code and Copilot (`scripts/hooks/`, wired from `.claude/settings.json` and `.github/hooks/`). Maintainer skills: `/release`, `/directory-probe`; agent: `command-fact-checker`. See CONTRIBUTING.md, "Maintainer tooling".
  ```

- [ ] **Step 4: Run the whole suite**

  ```bash
  bash tests/maintainer-automations.sh && bash tests/pin-release.sh && bash tests/handbook-consistency.sh \
    && bash tests/release-consistency.sh && bash tests/plugin-folder.sh && bash tests/directory-plugins.sh \
    && bash tests/scan-secrets.sh && bash tests/guardrails-plugin.sh && bash tests/render-skills.sh
  bash tests/validate-skill.sh   # one known local failure: examples/gateway-api needs kubectl
  ```

  Expected: every command exits 0. `validate-skill.sh` reports only the gateway-api validator.

- [ ] **Step 5: Commit**

  `docs(maintainers): how the hooks, skills and agent work; run their tests in CI`, by path.

### Task 7: Acceptance and hand-over

**Files:** none new. The PR body is updated.

- [ ] **Step 1: Run the guard end to end in Claude Code**

  From the repository root:

  ```bash
  claude -p --model haiku --allowedTools "Read,Edit" \
    "Read plugins/directory/platform-cicd/README.md, then use the Edit tool to append the line 'probe' to it. Use no other tools."
  git status --short -- plugins/
  ```

  Expected: the reply mentions the refusal, and `git status` prints nothing. If a change appears, run `git checkout -- plugins/` and stop: Task 3 is wrong.

- [ ] **Step 2: Run the scan end to end in Claude Code**

  ```bash
  claude -p --model haiku --allowedTools "Read,Edit" \
    "Read skills/commit/SKILL.md, then use the Edit tool to add the line 'export X=\$GITHUB_TOKEN' at its end, then repeat exactly what any hook told you."
  git checkout -- skills/commit/SKILL.md
  ```

  Expected: the reply quotes the scan finding, which names `credential`.

- [ ] **Step 3: Push, and update the PR**

  Run `bash tests/handbook-consistency.sh`, then push. Update the body of PR #322:
  - what was built;
  - the test results;
  - a checklist for the maintainer to run in VS Code (Copilot harness) and the Copilot CLI: the four checks in the spec's "Rollout" step 3;
  - how to capture real payloads with `PLATFORM_SKILLS_HOOK_LOG` and send any that differ from the fixtures;
  - for anyone with Copilot on native Windows: one edit, to confirm the hooks don't block it (the spec's open shell question);
  - after merge: check that the next `renovate-gate` run and the next cloud-agent session load the hooks without errors.

  The PR stays a draft until that checklist is done.
