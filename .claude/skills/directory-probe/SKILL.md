---
name: directory-probe
description: Find the text the Claude plugin directory flags, by pushing probe versions of a directory plugin to the branch its submission tracks and reading the scan. For maintainers.
disable-model-invocation: true
---

# Probe the plugin directory's scan

The Claude plugin directory scans each version of a submitted directory plugin (`plugins/directory/<plugin>/`) and labels files. The labels depend on context, so the way to find the text it flags is to push probe versions and read the results. This is the method that found every directory finding in 2.0.3 and 2.0.4.

## Probes run on the real submissions

There are no separate test listings. To probe a plugin, the maintainer points that plugin's real submission at a probe branch in the directory's publisher portal. The branch names are short, such as `directory/cicd-probe` for `platform-cicd` (`git branch -r | grep directory/` lists them). Ask the maintainer which branch the submission tracks, and use exactly that name: a push to any other branch reaches no submission. Submission IDs are never committed to this repository.

So a probe version can be published or appealed. Two hard rules follow:

- A version that carries split copies, or text still being tried, is a test. Never appeal it or submit it.
- When a round of probes ends, push the clean candidate back to the branch as a fresh commit. The version a submission is left on must always be byte-identical to a build of the sources. That is the only kind of version that may be appealed.

## Rules

- **Never push to a branch whose submission has an open appeal.** A new version closes the appeal. Before every push, ask the maintainer whether an appeal is open.
- **Push only after the maintainer's yes.** The request names the submission and lists the files the version adds beyond the clean build. It also says that the push replaces the version under scan.
- Don't use the portal's "Submit latest version".
- Fixes go into `skills/` and `references/`, and ship in a release PR. Probe branches are throwaway.
- Never touch the working tree or `plugins/directory/` in the checkout. `plugins/directory/` is never rebuilt outside a release PR. Everything below happens in a temporary folder and a temporary index.
- After the release ships, remind the maintainer to point each submission back at its usual branch.

## 1. Build the candidate outside the checkout

Apply the fix to `skills/` or `references/` on a working branch, and run `bash scripts/directory-scan.sh <file>` on each changed file. Then build into a temporary folder:

```bash
work="$(mktemp -d)"
bash scripts/build-directory-plugins.sh --out "$work/build"
```

`--out` takes a path that doesn't exist yet. `$work/build/<plugin>/` is the candidate.

## 2. Add probe copies (optional)

To test several ideas in one round, add split copies, with one section or table row in each, such as `references/<name>-f2.md` or `skills/<skill>/zc1.md`. Probe paths are relative to `plugins/directory/<plugin>/`.

- Cut the pieces from the built file in `$work/build/<plugin>/`, not from the source, so they carry the build's rewrites.
- Put them in `$work/probe/` with the same layout, for example `$work/probe/references/gcp-f2.md`.
- Keep the number of high-label files small, so the five-file cap (see "Reading a scan") doesn't hide the answer.

A clean candidate has no probe copies and no `$work/probe/` folder.

## 3. Build the probe commit

This writes only git objects and a temporary index. It creates no branch and changes no file in the checkout. Run it as one script, in the parentheses: shell variables may not carry over between commands in your tool, and the parentheses keep `set -e` and the temporary index out of your shell.

```bash
(
set -euo pipefail
plugin=platform-cicd               # the folder under plugins/directory/ being probed
branch=directory/cicd-probe        # exactly the branch the submission tracks, as the maintainer named it
work=/tmp/tmp.XXXXXXXX             # the folder from step 1
message="probe(platform-cicd): <what this version tests>"

git fetch origin
# The branch's tip now. Step 4 replaces only this version; empty if the branch is new.
lease="$(git rev-parse --verify --quiet "refs/remotes/origin/$branch" || true)"
export GIT_INDEX_FILE="$work/index"   # temporary index; the checkout's own index is untouched
git read-tree origin/main
# -f: the checkout's HEAD may be behind origin/main. --ignore-unmatch: a new plugin.
git rm --cached -r -q -f --ignore-unmatch "plugins/directory/$plugin/"
add_tree() {   # add every file under $1 at plugins/directory/$plugin/<same path>
  (cd "$1" && find . -type f | sed 's|^\./||') | while IFS= read -r f; do
    blob="$(git hash-object -w "$1/$f")"
    git update-index --add --cacheinfo "100644,$blob,plugins/directory/$plugin/$f"
  done
}
add_tree "$work/build/$plugin"
if [ -d "$work/probe" ]; then add_tree "$work/probe"; fi
tree="$(git write-tree)"
unset GIT_INDEX_FILE
commit="$(git commit-tree "$tree" -p origin/main -m "$message")"
echo "commit: $commit"
echo "lease:  ${lease:-<empty: the branch does not exist yet>}"
git diff --stat origin/main "$commit"   # what this version changes: use it in the request for a yes
)
```

For the clean candidate, check that the version is byte-identical to the build:

```bash
check="$(mktemp -d)"
git archive "<commit>" "plugins/directory/<plugin>" | tar -x -C "$check"
diff -r "$check/plugins/directory/<plugin>" "<work>/build/<plugin>" && echo "byte-identical"
```

## 4. Push, after the maintainer's yes

Ask whether the submission has an open appeal. If it has, stop. Otherwise ask for a yes, naming the submission (plugin and branch), the files the version adds (the probe copies, or "none: the clean candidate"), and saying that the push replaces the version the directory is scanning. Then push the commit step 3 printed, with the lease it printed:

```bash
branch=directory/cicd-probe   # exactly the branch the submission tracks, as the maintainer named it
# No fetch first: the lease is the tip from step 3, so a version pushed since
# then is not overwritten. For a new branch, leave <lease> empty.
git push --force-with-lease="refs/heads/$branch:<lease>" origin <commit>:refs/heads/$branch
```

If the push is rejected as stale, someone pushed to the branch since step 3. Stop and ask the maintainer.

## 5. Get the result

The result arrives 6 to 7 minutes after the push. The person reads the version's entry on the Versions tab and pastes the findings in. An agent with a browser tool may read it, with the person's OK.

## Reading a scan

- Each finding lists at most five files, with one label each.
- Files are sorted by label, then by path in ASCII order. The labels, highest first:
  1. package settings
  2. settings, credentials, hooks or agents
  3. shell command, variable or character code
  4. install
  5. download, web address or link
- A file that sorts below five others doesn't show. That is why a round keeps few high-label files.

## What the results mean

- Labels depend on each file's content, not on keywords: the same sentence passed in one file and was flagged in another. Confirm a fix in the real file with a new version, not with grep.
- A version whose only finding is "Earlier versions didn't pass" is clean. If it is the clean candidate, appeal it. If it carries probe copies, push the clean candidate first, wait for its result, and appeal that.
- "Needs a person's approval" doesn't always come back the same for the same content.

## Ending a round

Push the clean candidate as a fresh commit: steps 1 and 3 with no `$work/probe/` folder and a new message, the byte-identical check, then the appeal question and the yes. Only that version may be appealed. The fix itself stays in `skills/` or `references/` on the working branch, and ships in the next release PR.
