---
name: release
description: "Release platform-skills as its maintainer: bump the version, rebuild, open the content PR, then the pin PR, then tag. Stops for a yes before each push, merge and tag."
argument-hint: "<version, e.g. 2.0.5>"
disable-model-invocation: true
---

# Release platform-skills

You walk the maintainer through a release, following "Release Process" in `CONTRIBUTING.md`. The new version is the one the person gave when they started this skill, for example `2.0.5`. If they gave none, ask for it. It has the form `X.Y.Z` and is higher than `version` in `.claude-plugin/plugin.json`.

A release has three stop points: the content PR, the pin PR and the tag.

## Rules

- **Stop for the maintainer's yes before each outward step:** every commit and push, every PR you open, every merge and the tag. Say exactly what you will run: the branch, the commit message, the PR title, the merge or the tag. A yes covers that one step only. If the answer is no, or a change, stop and do what the maintainer asks.
- **Merge only after green CI and the maintainer's agreement.** Wait until every check on the PR passes (`gh pr checks <number> --watch`). If the maintainer wants to merge it themselves, wait for that.
- **Ask about directory appeals before every merge.** The directory plugins follow `main`, and the content PR rebuilds `plugins/directory/`, so a merge can publish a new version under scan, and a new version closes an open appeal. Before each merge, ask: "Is any directory submission's appeal open?" If the answer is yes, or the maintainer isn't sure, stop and wait.
- **No AI co-author trailer on release commits.** No `Co-Authored-By` line for Claude, Copilot or any other AI, even if your tool adds one by default.
- **Never hand-edit `plugins/platform-skills/` or `plugins/directory/`.** Their build scripts rebuild them in the content PR, and nowhere else. If a check fails on them, fix the source in `skills/`, `references/` or `examples/` and rebuild.
- **Run `bash tests/handbook-consistency.sh` before every push**, the tag push included.
- When a check fails, stop and report it with its output. Don't skip it or work around it.

Shell variables may not carry over between commands in your tool, so the commands below use placeholders such as `<version>`. Fill in the real values.

## 1. Bump the version

1. Start from a clean tree and the latest `main`:

   ```bash
   git status --short        # must print nothing
   git fetch origin
   git switch -c release/<version> origin/main
   ```

2. Set the new version everywhere `tests/release-consistency.sh` and the related tests check it. Today that is:
   - `version` in `.claude-plugin/plugin.json` and in `plugins/platform-guardrails/.claude-plugin/plugin.json`;
   - every plugin's `version` in `.claude-plugin/marketplace.json`. Leave each `source.sha` alone: the pin PR sets it;
   - `.cursorrules`, `.cursor/rules/platform-skills.mdc`, `.github/copilot-instructions.md`, the verify output in `INSTALLATION.md`, and the badge and "Current release" line in `README.md`.

   Then search for the old version everywhere else, leaving out the generated folders (step 2 rebuilds them) and the changelog's history:

   ```bash
   git grep -n -F '<old version>' -- ':!plugins/platform-skills' ':!plugins/directory' ':!CHANGELOG.md'
   ```

   Update each match that names this repository's release. Leave matches that are some other tool's version.

3. Add a `## [<version>] - <YYYY-MM-DD>` section at the top of `CHANGELOG.md`, above the previous release. Base it on what merged since the last tag: `git log --oneline v<old version>..origin/main`.

## 2. Rebuild and check

```bash
bash scripts/build-plugin.sh              # plugins/platform-skills/
bash scripts/build-directory-plugins.sh   # plugins/directory/*
bash scripts/build-commands.sh            # COMMANDS.md

bash tests/plugin-folder.sh --strict
bash tests/directory-plugins.sh --strict
bash tests/release-consistency.sh
bash tests/editor-version-consistency.sh
bash tests/guardrails-plugin.sh
bash tests/validate-skill.sh
bash tests/scan-secrets.sh
bash tests/handbook-consistency.sh
bash tests/marketplace-pins.sh            # structure only; step 4 pins
```

If `claude` is installed, also run `claude plugin validate --strict .claude-plugin/marketplace.json` and `claude plugin validate --strict plugins/platform-skills`.

Together these cover the release checklist in `CLAUDE.md`: the root `SKILL.md` matches `skills/platform-skills/SKILL.md`, the versions agree, every example README has a `Status:` label, and both generated folders are an exact rebuild after the version bump. If a check fails only because a local tool is missing, such as `kubectl` for `validate-skill.sh`, say so: CI runs it.

## 3. Content PR (stop)

Show the maintainer `git status --short`, the check results, the commit message and the PR title. Ask for a yes to commit, push and open the PR. Then:

```bash
git add <each file this release changed>   # no stray files
git commit -m "release: <version>, <one-line summary>"
bash tests/handbook-consistency.sh
git push -u origin release/<version>
gh pr create --base main --title "release: <version>, <one-line summary>" --body "<the new CHANGELOG section>"
```

Watch CI with `gh pr checks <number> --watch`. When every check is green, ask: "Is any directory submission's appeal open?" If it is, stop. Otherwise ask for a yes to merge. Merge the way recent release PRs were merged (squash: `gh pr merge <number> --squash`), or wait while the maintainer merges it. Then read the content merge commit:

```bash
gh pr view <number> --json mergeCommit --jq .mergeCommit.oid
```

## 4. Pin PR (stop)

`scripts/pin-release.sh` creates the branch `release/pin-<version>` and commits on it, locally: nothing leaves the machine until the push below. Ask for a yes to run it, naming the content merge commit. Then:

```bash
git fetch origin
bash scripts/pin-release.sh <content merge commit>
```

`scripts/pin-release.sh` checks that the working tree is clean and the commit is on `origin/main`. It branches `release/pin-<version>` from `origin/main` and sets every `plugins[].source.sha` in `.claude-plugin/marketplace.json` to the commit. It checks that only that file changed, commits `chore(release): pin marketplace to the <version> content merge`, and runs `bash tests/marketplace-pins.sh --release HEAD`. It never pushes. Its exit code:

- **0:** done. It prints the next steps.
- **1:** a check failed. Report its message and stop. Don't pin by hand.
- **2:** wrong usage. Check the commit you passed.

The pin PR touches only `.claude-plugin/marketplace.json`: `git diff --name-only origin/main...HEAD` must print just that file. Ask for a yes to push and open it. Then:

```bash
bash tests/handbook-consistency.sh
git push -u origin release/pin-<version>
gh pr create --base main --title "chore(release): pin marketplace to the <version> content merge" --body "Sets every plugin's source.sha to <content merge commit>, the merge of #<content PR number>."
```

Watch CI. As in step 3, ask whether any directory submission's appeal is open, then ask for a yes to merge.

## 5. Tag (stop)

After the pin PR merges, check that `main` is its merge commit:

```bash
git switch main
git pull --ff-only
gh pr view <pin PR number> --json mergeCommit --jq .mergeCommit.oid
git rev-parse HEAD                                 # must print the same commit
bash tests/marketplace-pins.sh --release HEAD      # what release.yml runs on the tag
```

If `main` has moved past the pin merge, stop and ask the maintainer. Don't tag.

Ask for a yes to create and push the annotated tag. Then:

```bash
git tag -a v<version> -m "Release v<version>" <pin merge commit>
bash tests/handbook-consistency.sh
git push origin v<version>
```

Watch `release.yml`:

```bash
gh run list --workflow release.yml --limit 1
gh run watch <run id> --exit-status
```

When it passes, give the maintainer the GitHub Release link. Point them to the "Post-Release" checks in `CONTRIBUTING.md`.
