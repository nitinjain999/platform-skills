# Improvement Plan After 2.0.0

> **How to use this plan:** Each numbered item stands alone. It gives the problem with its evidence, the change, how to tell the change worked, and a rough size. Steps use checkbox (`- [ ]`) syntax so progress can be tracked in this file. Nothing here has been done yet unless a line says so. The removal list is for the owner to choose from; nothing was deleted while writing this plan.

**Goal:** Make platform-skills the skills a platform engineer reaches for first, in both Claude Code and GitHub Copilot, and be able to show that they help.

**Baseline:** Measured on 2026-12-12 against commit `c995e1d` (v1.45.10 plus 14 Renovate merges). The release branch `fix/directory-domain-split` had other people's uncommitted work in it while this was written, so each number says whether it comes from the commit ("at HEAD") or from the files on disk ("working tree", last checked 10:26 UTC). Section "How the numbers were measured" gives the commands.

**Not covered, because it is already in progress today:** the directory domain split (`plugins/directory/`, `scripts/build-directory-plugins.sh`, `scripts/directory-plugins.json`), the repair of CI on `main` and the six open Renovate pull requests, and the check of Copilot install steps against GitHub's current documentation. This plan takes those as given and only notes where its own findings touch them.

**The repository in numbers:** 1,332 tracked files, 15.2 MB. 52 skills (51 commands plus the router), 71 reference guides, 38 example folders. 76 stars, 16 forks. One maintainer wrote 352 of the 395 commits made by people; Renovate made another 56. 67 releases since 2026-04-02.

---

## Summary: what to do first

Ordered by when to start, not by importance. Item 3 matters most for the goal; items 1 and 2 are cheap and protect today's release.

| # | Change | Why, in one line | Size | When |
|---|---|---|---|---|
| 1 | Make a failing check block a merge (full list item 10) | The ruleset on `main` requires no status check. 11 of the 14 Renovate pull requests merged on 2026-11-03 and 11-05 had a failing check, and `main` has been red since. | 1 hour once `main` is green | Today |
| 2 | Finish the single install story (item 6) | `INSTALLATION.md` was rewritten today, but the website home page and `docs/TEAM_ROLLOUT.md` still show older commands, one of which uses a flag `install.sh` does not have. No install path was run on a real client for this review. | 1 hour today, half a day later | Today, then 2.1 |
| 3 | Measure what each skill adds over no skill, and let the result decide what stays (item 1) | Evals cover 7 of 52 skills. Where a comparison exists, the gain over a bare model was +0.22, +0.03 and +0.00. Nothing measures Copilot. | 1 to 2 weeks | 2.1 |
| 4 | Give every skill description a "use when" clause and a size budget, checked in CI (item 3) | 23 of 52 descriptions do not say when to use the skill. Together the descriptions are about 21,700 characters, which by my arithmetic is well over what Claude Code lists by default. | 2 to 3 days | 2.1 |
| 5 | Generate every list, count and version from one source, and drop the channels that cannot keep up (item 9 and "What to remove") | The version is typed by hand into 9 files. README badges say 69 domains and 28 examples; the real counts are 71 and 38. The wiki stopped at v1.22.0. | 3 to 5 days | Starts today, finishes in 2.1 |

**Fix before the 2.0.0 tag** (details in "What can still go into 2.0.0 today"):

- `website/src/pages/index.tsx` lines 255 to 307 show install commands that disagree with `INSTALLATION.md`, including `./install.sh --cursor --target . --upgrade`. `install.sh` has no `--upgrade` flag.
- The directory plugin `platform-devex` ships the `setup-agents` skill without six of the guides it tells the agent to read and without `assets/`. The skill cannot do its job there.
- `SECURITY.md` says the project ships "not executable production code" and supports "Latest (v1.x)". Both are wrong for 2.0.0.
- `README.md` line 122 still says "Current release: v1.45.10" and "50+ wiki pages"; the badges on lines 5 and 7 carry stale counts.
- `.github/skills/code-review/SKILL.md` section 3 tells the reviewer to require a `commands/<name>.md` file and a `commands` array in `plugin.json`. That layout no longer exists.

---

## What to remove

Verdicts: **remove now** is safe for today's release. **Remove later** needs a deprecation note first, as `CLAUDE.md` ("Deprecation Policy") asks. **Keep** means the evidence does not support removal.

Sizes are tracked bytes. "Last change" is the date of the last commit that touched the path. "Nothing references it" means a `git grep` for the name found no hit outside `CHANGELOG.md`, `plugins/` (a generated copy) and `docs/plans/`.

### Already removed in today's working tree

At 10:26 UTC these seven files were deleted on disk by the release work, not by this plan: `LAUNCH.md`, `QUICKSTART.md`, `GETTING_STARTED.md`, `EDITOR_INTEGRATIONS.md`, `HOW_IT_WORKS.md`, `BEFORE_AFTER.md`, `PROMPTS.md` (87 KB together). The evidence supports it: they repeated the install steps in different words, `GETTING_STARTED.md` listed 46 commands under a heading that said 51, `EDITOR_INTEGRATIONS.md` told readers to run `gh extension install github/gh-copilot`, and `LAUNCH.md` (one commit, 2026-05-30) was linked from nowhere and said "37 domain guides".

Two things to settle before the tag:

- [ ] The 2.0.0 changelog entry should say where each file's content went, so someone following an old link can find it.
- [ ] Decide whether links from outside the repository matter. A deleted file is a 404 on GitHub. If they matter, leave a three-line stub in `QUICKSTART.md` and `GETTING_STARTED.md` that points to `INSTALLATION.md`, and remove the stubs in 3.0. I could not measure how many outside links exist.

### Remove now

| Path | Size | Evidence | What needs updating |
|---|---|---|---|
| `docs/AWESOME_LIST_SUBMISSIONS.md` | 3,812 B, one commit, 2026-05-30 | Nothing references it. Its six-item checklist has no item ticked after six months. | Nothing. Move the six items into one GitHub issue if they are still wanted. |
| `tessl.json` | 349 B, one commit, 2026-05-24 | Nothing references it. The Tessl publish workflow reads `tile.json`, not this file. | Nothing. |
| `evals/flux-helmrelease/`, `evals/opa-policy/`, `evals/pr-triage/`, `evals/instructions.json` | 10 files, 11,906 B, last change 2026-09-27 | Replaced by `plugin-evals/` on 2026-10-11. The only mentions left are "Ported from" notes. | The "Ported from" wording in `plugin-evals/README.md` and three `prompt.md` files, and the message at `tests/plugin-evals-structure.sh` line 38. Keep `evals/token-optimizer/` (see Keep). |
| `scripts/add-frontmatter.sh`, `scripts/add-cmd-frontmatter.sh` | 4,274 B and 3,633 B, last change 2026-06-20 and 2026-10-11 | One-time migration scripts. No workflow, test, script or document calls them. | Nothing. |
| `examples/demo/*/demo.gif` (6), `examples/demo/*/demo.tape` (6), `scripts/gen-demo-gifs.sh` | 6,242,491 B of GIFs (41% of all tracked bytes), 8,704 B of tapes, 1,235 B script | The GIFs are referenced only by the tapes and the script. No README or website page shows them. The tapes `echo` pre-written findings; they do not record the tool running. The generated plugin folder already leaves them out. | Nothing. Keep the `bad.*` and `fixed.*` files in the same folders: `renovate.json` and the tests use them. Removing the GIFs shrinks a shallow clone and the release archive, not the history. |
| The GitHub wiki (a repository setting, not a tracked path) | 64 pages, 181,915 B, last commit 2026-05-22 | Stopped at v1.22.0 ("27 commands"). It still has `Command-review` and `Command-helmcheck`, which were renamed to `pr-review` and `helmchart`, and has no page for at least 11 newer skills, including `kubescape`, `gateway-api` and `finops`. The website now builds the same pages from `skills/` and `references/`. | Turn the wiki off in repository settings (the pages are kept and come back if it is turned on). Delete `CONTRIBUTING.md` lines 251 and 252 and the words "50+ wiki pages" in `README.md` line 122. |
| "Install yq" step in `.github/workflows/validate.yml` (lines 281 to 284) and `.github/workflows/release.yml` (line 193) | 4 lines each | Downloads the newest `yq` binary from `releases/latest` with no version and no checksum. A comment at `validate.yml` line 500 says "jq and yq are on the runner". | Confirm with one CI run that `yq` is found without the step. If today is too tight for that, pin a version and checksum instead and remove the step in 2.1. |
| README count badges (`README.md` lines 5 and 7) | 2 lines | They say 69 domains and 28 examples. There are 71 reference guides and 38 example folders. A hand-typed count goes stale at the next release. | Nothing. |
| Duplicate issues #269, #276, #284, #287, #289, #291, #292, #293 | 8 of the 10 open issues | All are the same automated report, "[aw] Renovate Gate has stale lock file", opened between 2026-11-02 and 12-11. | Close seven and keep one until the lock file fix lands. |

### Remove later

| Path | Size | Evidence | What has to happen first |
|---|---|---|---|
| Root `SKILL.md`, `agents/openai.yaml`, and `install.sh --codex` | 27,545 B and 289 B | `SKILL.md` is a byte-for-byte copy of `skills/platform-skills/SKILL.md`; both have about 51 commits because every router change is made twice, and a release rule in `CLAUDE.md` exists only to check they match. `INSTALLATION.md` now calls `--codex` "the older, single-skill install" and sends Codex users to `--skills`. | Say in the 2.0.0 changelog that `--codex` is deprecated. `tile.json` also points at root `SKILL.md`, so this goes together with the Tessl decision below. Then remove the flag, both files, release check (1) in `CLAUDE.md` and the tests that compare the copies. |
| `.cursorrules` | 7,883 B, 31 commits | It gets a version bump at every release. `INSTALLATION.md` says "Cursor's current docs describe only `.cursor/rules/*.mdc`", and `.cursor/rules/platform-skills.mdc` already carries the same rules. | Deprecation note in 2.0.0. Then drop it from `install.sh --cursor`, from `tests/editor-version-consistency.sh` and from the list of files that carry the version. |
| `tile.json`, `.github/workflows/tessl-publish.yml`, Tessl badge at `README.md` line 10 | 1,168 B and 1,002 B | `tile.json` says version 1.29.0 and last changed on 2026-05-30, sixteen minor versions ago. The workflow runs only by hand. The badge sends readers to that listing. I could not check what the live listing shows. | Decide today: either publish 2.0.0 to Tessl as part of the release and add that step to the release checklist, or remove the badge today and the two files after a deprecation note. |
| `tests/validate-ci.sh` | 8,737 B | No workflow runs it and no other test calls it. Its checks (version in `.github/copilot-instructions.md`, `install.sh --help`) are repeated in `tests/release-consistency.sh`, `tests/editor-version-consistency.sh` and `tests/handbook-consistency.sh`. | Move any check that exists only here into `tests/handbook-consistency.sh`, then delete it. See item 10. |
| `.github/workflows/renovate-gate.md`, `renovate-gate.lock.yml`, `.github/aw/actions-lock.json` | 11,711 B, 124,571 B, 376 B | Its "activation" check failed on all 11 of the Renovate pull requests that were merged red, and it opened the 8 duplicate issues above. A gate that is always red taught the habit of merging through red. | Today's CI work is repairing it. Keep it only if it then stays green on Renovate pull requests for 30 days without a hand fix. If not, remove it and rely on the required check from item 10. |
| `skills/fluxcd/` as a separate skill | 7,730 B (`skills/gitops/` is 19,905 B) | Both descriptions promise the same two things: a five-workflow debug trace and a six-phase audit, for Flux. Neither says when to use it rather than the other. | Merge `fluxcd` into `gitops` or give each a clear boundary. A skill rename or removal is a breaking change, so announce in 2.x and do it in 3.0, unless the owner prefers to do it today while the major version is open. |
| `CHANGELOG.md` entries for 1.x | 248,122 B, 67 releases | It is the largest Markdown file in the repository and is edited in every release. It is not shipped in the plugin folder, so this is only about reading and merge conflicts. | Low priority. Move entries before 2.0.0 to `docs/CHANGELOG-1.x.md` and link it from the top. |

### Keep

| Path | Size | Why it stays |
|---|---|---|
| `website/` | 13 files, 769 KB (721 KB is `package-lock.json`) | `website/docusaurus.config.js` builds the pages from `skills/` and `references/`, so the content cannot drift. Only the home page is written by hand, and that page is the problem (item 6). |
| `assets/` | 13 files, 13 KB | Templates that the `setup-agents` guides and the `awesome-docs` skill copy. |
| `plugins/platform-skills/`, `plugins/platform-guardrails/` | 416 files, 3.1 MB; 7 files, 78 KB | Generated. The marketplace entry installs from these folders. |
| `plugin-evals/` | 47 files, 21 KB | The current eval suite. |
| `evals/token-optimizer/` | 141 files, 202 KB | Read by the `token-optimizer` skill's benchmark mode. |
| `docs/plans/`, `docs/specs/` | 3 files, 111 KB; 2 files, 17 KB | A record of why things were built. Not shipped. Move the one file under `docs/superpowers/specs/` into `docs/specs/`, and add a one-line status ("done", "dropped") at the top of each plan so a reader knows whether `2026-05-30-viral-adoption-sprint.md` and its "50k GitHub stars" goal still stand. |
| `COMMANDS.md` | 20,588 B in the working tree (132,955 B at HEAD) | Now generated by `scripts/build-commands.sh`. |
| `.cursor/rules/*.mdc` | 4 files, 12 KB | The format Cursor documents today. |
| `.github/copilot-instructions.md` | 18,054 B | Needed for Copilot, but too large for a file that loads into every chat. Shrink it (item 7). |
| `agents/platform-bulk-reader.md` | 2,898 B | A shipped subagent that `README.md` describes. |
| `docs/TEAM_ROLLOUT.md` | 7,512 B | Linked from `README.md` line 119. Its commands need the fix in item 6. |
| `tests/release-consistency.sh` | 15,416 B | Not run by CI today, but `CONTRIBUTING.md` relies on it for releases. Wire it in (item 10). |
| The ten agent-tooling skills (`token-optimizer`, `self-improve`, `ai-governance`, `setup-agents`, `awesome-docs`, `document`, `product`, `commit`, `mcp`, `aws-profile`) | about a fifth of the skills | No usage data exists, so there is no evidence for removal. Item 5 proposes how to decide. |

### One policy question for the owner

`CLAUDE.md` says to mark a pattern deprecated in the current version and remove it in the next major version. Read strictly, everything under "Remove later" waits for 3.0. Today's 2.0.0 is the one day when removals are cheap. Suggested reading: the policy covers skills, commands and config keys that users call by name. Documents, internal scripts and publishing channels can go after one release with a changelog note.

---

## What can still go into 2.0.0 today

Each line is small and touches text or settings only. Line numbers are from the working tree at 10:26 UTC.

**Install and first-run text**

- [ ] `website/src/pages/index.tsx` lines 255 to 307: make the four tabs show the same commands as `INSTALLATION.md`. Today they show `claude plugin install platform-skills` without the marketplace name, "Open Cursor Settings → Rules → search platform-skills in the marketplace" (nothing in the repository shows it is listed there), `./install.sh --cursor --target . --upgrade` (no such flag; `install.sh` accepts `--all`, `--claude`, `--codex`, `--cursor`, `--copilot`, `--skills`, `--skills-dir`, `--target`), `copilot plugin marketplace add` and `copilot plugin install` (a route `INSTALLATION.md` does not give), and `codex skill add nitinjain999/platform-skills` (also not in `INSTALLATION.md`). The agent checking Copilot docs should say which Copilot route is right; the website and `INSTALLATION.md` must then agree.
- [ ] `docs/TEAM_ROLLOUT.md` lines 31 to 40 and 216: `claude plugin install platform-skills` with no `marketplace add` before it, and `./install.sh --codex`, `--cursor` and `--copilot` without `--skills`. Match `INSTALLATION.md`.
- [ ] `README.md` line 122: update the release line and delete "50+ wiki pages". Lines 5 and 7: delete the count badges. Line 10: Tessl badge, per the decision above.
- [ ] `INSTALLATION.md` line 3 says "51 command workflows" and line 40 shows `v1.45.10` in sample output. Check both after the version bump.

**Trust**

- [ ] `SECURITY.md` line 5: replace "it ships documentation and example configurations, not executable production code" with what `README.md` now says under "What runs on your machine": `install.sh`, helper scripts such as `examples/triage/scripts/triage_helper.py`, and the hooks in the optional `platform-guardrails` plugin. Line 9: "Latest (v1.x)" becomes 2.x.
- [ ] `CONTRIBUTING.md` line 481: `claude plugin publish .` is not a documented Claude Code command. Remove the line or replace it with the real release steps.
- [ ] `.github/skills/code-review/SKILL.md` section 3: remove the requirement for `commands/<name>.md` and for a `commands` array in `.claude-plugin/plugin.json`. The ruleset on `main` asks for a Copilot code review, and this is the file that tells that review what to demand.

**Skills that cannot reach their guides** (item 2)

- [ ] Add a "read this guide first" line to four skills whose guides exist but are never named: `skills/helmchart/SKILL.md` → `references/helm.md`, `skills/opa/SKILL.md` → `references/opa.md`, `skills/linkerd/SKILL.md` → `references/linkerd.md`, `skills/terraform/SKILL.md` → `references/terraform.md`. Rebuild to a scratch folder with `bash scripts/build-directory-plugins.sh --out <new folder>` and check the plugins stay under the limit in `scripts/directory-plugins.json` (`maxTextBytes`, 491,520 bytes, which is 480 KiB). Before this change the script reported 390 KiB for `platform-security` and 299 KiB for `platform-kubernetes`; the four guides add 7 to 16 KB each.
- [ ] `skills/fluxcd/SKILL.md` lines 138 to 148 and `skills/gitops/SKILL.md` line 228 link to `../references/…`. From `skills/fluxcd/` that points at `skills/references/`, which does not exist. Use the same form as the other skills.
- [ ] `setup-agents` in the directory build: `platform-devex` ships the skill with `references/setup-agents.md` only. That guide sends the agent to six `setup-agents-*.md` files and to `assets/`, none of which is in the plugin. Either add `setup-agents` to `excluded` in `scripts/directory-plugins.json`, as was done for `aws-profile`, or ship the guides and accept that the template steps will not work there. Excluding is the honest choice, because the directory plugins carry no `assets/`.

**Settings, no commit needed**

- [ ] Repository description: it mentions "an optional Claude plugin layer" and not Copilot. Homepage: empty; set it to the docs site. Topics: add `agent-skills`, `github-copilot`, `claude-code`, `cursor`, `gitops`, `fluxcd`; remove `datadog-agent`, `datadog-security`, `dynatrace-setup`.
- [ ] Turn off the wiki. Close the duplicate issues.
- [ ] When `main` is green: add `Validation Summary` (the last job in `.github/workflows/validate.yml`, line 548) as a required status check in ruleset "Main" (id 14625918).

**Changelog**

- [ ] Say where each removed document went, and list the deprecations chosen from "Remove later".
- [ ] Optional, owner's call: `skills/aws/` covers CloudFront, WAF, Lambda@Edge and Firewall Manager, not AWS in general. If it is ever to be renamed (for example to `aws-edge`), today costs least. If not today, fix the description in 2.1 (item 3) and leave the name until 3.0.

---

## Full list by theme

### Theme A: Evidence that the skills help

#### 1. Measure what each skill adds, and act on it

**When:** 2.1. **Size:** 1 to 2 weeks to write cases, plus the cost of each run.

**Problem.** The promise of this project is that an agent with these skills answers platform questions better than the same agent without them. The evidence for that today is thin:

- `plugin-evals/` has 7 cases covering 7 of 52 skills.
- Three cases compare with and without the plugin. In the first full run (2026-10-11, `plugin-evals/baseline.json`) the gain was +0.22 for `opa-policy`, +0.03 for `pr-triage` and +0.00 for `flux-helmrelease`. `plugin-evals/README.md` says why: "The ported checklists mostly test knowledge a capable model already has".
- The four `*-trigger` cases check only that the Skill tool was called. No grader checks that a reference guide was read or that the answer used it.
- The suite is "Not wired into CI yet: the repository has no model credential" (same README). `kubescape-trigger` has no recorded baseline.
- Nothing measures Copilot, Cursor or Codex.

Without this, every other quality decision in this plan is opinion: which skills to keep, which descriptions work, whether a rewrite helped.

**Change.**

- [ ] For each skill, write two cases. One asks for something a bare model is likely to get wrong and the guide gets right: a recent API change, a version-specific default, a step people skip. Good sources are `references/fluxcd-migration.md`, `references/gateway-api.md` and `references/kubescape-operator.md`. The other is a trigger case whose prompt does not name the tool ("pods keep getting evicted on the spot nodes", not "debug Karpenter").
- [ ] Add cases that should load no skill (a Python question), and cases for look-alike pairs: `fluxcd` and `gitops`, `kubescape` and `kubescape-operator`, `trivy` and `checkov` and `preflight`.
- [ ] Record the with-plugin and without-plugin score for every case and publish the table in `plugin-evals/README.md`.
- [ ] Set a rule and write it in `CONTRIBUTING.md`: a skill that shows no gain after one rewrite is merged into a neighbour or dropped, with the deprecation note the policy asks for.
- [ ] For Copilot, start with a manual protocol, because I know of no runner for it: ten fixed prompts, run in VS Code agent mode and in Copilot CLI before each minor release, recording which skill loaded and whether the answer used the guide. Keep the results in a dated file under `plugin-evals/`.
- [ ] Add a model credential as a repository secret and run the suite before each minor release, not on every pull request. The first run cost "about $4.80 for the six cases" (same README), so about $0.80 a case. A hundred cases would be about $80 a run; that figure is my extrapolation.

**How to tell it worked.** Every skill has at least two cases. The published table shows a gain per skill. The 2.1 changelog can say "N of 52 skills improve the answer by at least 0.1 on our cases", with a number in place of N.

#### 2. Every skill must be able to reach its guides

**When:** worst cases today (listed above), the rest in 2.1. **Size:** 2 hours today, 1 day for the tests.

**Problem.** The design is that a short skill sends the agent to a long guide. In several places that hand-off is broken or missing.

- Six skills name no reference guide: `debug`, `helmchart`, `linkerd`, `opa`, `preflight`, `terraform`. Yet `references/helm.md` (16,385 B), `references/linkerd.md` (12,390 B), `references/opa.md` (15,080 B) and `references/terraform.md` (7,167 B) exist. Only the router names them. The same is true of `references/argocd.md` (1,964 B), `references/aws.md` (6,132 B) and `references/platform-operating-model.md` (3,080 B).
- A directory build run today into a scratch folder left 14 of the 71 guides out of every plugin: the seven above and seven `setup-agents-*.md` files. The `setup-agents` case is described under "today".
- `skills/fluxcd/SKILL.md` and `skills/gitops/SKILL.md` use `../references/` links that point at a folder that does not exist.
- About 260 mentions across the skills use a bare `references/x.md`. In the portable install the guide is copied beside the skill, so that works. In the Claude plugin the guides sit at the plugin root, two folders above the skill. I could not confirm in a live session that Claude Code finds them every time.

**Change.**

- [ ] Do the three "today" steps above.
- [ ] Add a test: every file in `references/` is named by at least one skill, or by a guide that a skill names. Put it in `tests/validate-skill.sh`.
- [ ] Add a second test to `tests/directory-plugins.sh` and `tests/plugin-folder.sh`: every guide named by a shipped file is shipped in the same plugin.
- [ ] Decide one way to write the path to a guide, check it in a live Claude Code session and in VS Code with Copilot, and make `scripts/render-skills.sh` and the two build scripts enforce it.
- [ ] In item 1, add a grader that checks the guide was read in at least one case per skill.

**How to tell it worked.** Both tests pass. The list of guides that ship nowhere is empty, or each entry has a written reason.

### Theme B: Skill quality and consistency

#### 3. Descriptions that tell the agent when to use the skill

**When:** 2.1. **Size:** 2 to 3 days.

**Problem.** The description is the only part of a skill the agent sees before it decides to load it. Both Claude Code and Copilot choose from descriptions.

- 23 of 52 skills have no "use when" clause anywhere in their front matter: `aws`, `aws-profile`, `azure`, `compliance`, `composite-actions`, `datadog`, `debug`, `document`, `dynatrace`, `fluxcd`, `github-actions`, `gitops`, `kubernetes`, `linkerd`, `linux`, `mcp`, `observability`, `openshift`, `preflight`, `product`, `renovate`, `secrets`, `terraform`. That list holds most of the core skills.
- Compare `kubernetes`: "Cluster baseline scaffolding, RBAC diagnosis and generation, workload hardening, and structured pod/scheduling debug for plain Kubernetes across all distributions." with `keda`, which ends: 'Use when asked to "add KEDA autoscaling", "debug why my ScaledObject isn't scaling", "review my KEDA config"'. The second gives the agent phrases to match. About half the skills follow the second form; these 23 do not.
- The descriptions add up to about 21,700 characters (shortest 121, longest 981 for `kubescape-operator`). Claude Code's documentation says the skill list is given 1% of the model's context window, and that when it overflows, "Claude Code drops descriptions starting with the skills you invoke least". By my arithmetic 1% of a 200,000-token window is about 8,000 characters, so this plugin alone would be about 2.7 times over, before the user's other plugins. I did not observe this in a live session.
- Many descriptions use the same words. "review" appears in 17, "debug" in 14, scanning or CVEs in 10. The agent has to choose between look-alikes with nothing to separate them.
- `aws` is described as CloudFront, WAF, Lambda@Edge and Firewall Manager. The name promises all of AWS.

**Change.**

- [ ] First check the budget in a live Claude Code session with the full plugin installed: are any descriptions shortened or missing? That settles whether the arithmetic above is right and what total to aim for.
- [ ] Set a standard in `CONTRIBUTING.md`: one sentence saying what the skill does; "Use when" with three to five phrases a user would type; "Not for X, use Y" naming the nearest neighbour. Set a per-skill limit and a total limit from the check above.
- [ ] Rewrite the 23, starting with the four in the README's "Try these first": `preflight`, `debug`, `terraform`, `pr-review`.
- [ ] Add the checks to `tests/validate-skill.sh`: "use when" present, per-skill length, total length.
- [ ] Use the trigger and look-alike cases from item 1 to confirm each rewrite.

**How to tell it worked.** The lint passes. In the eval table, trigger cases load the intended skill, and look-alike cases do not load the wrong one.

#### 4. Bring the older skills up to the newer ones, and keep version claims fresh

**When:** spread over 2.1 and 2.2. **Size:** 1 to 2 weeks in total, a skill at a time.

**Problem.** The skills were written over eight months and it shows.

- Size varies by a factor of 25. In the working tree nine skills are over 500 lines (`renovate` 827, `token-optimizer` 697, `preflight` 636, `helmchart` 632, `composite-actions` 575, `kubernetes` 525, `secrets` 520, `self-improve` 511, `karpenter` 502). The thinnest are `setup-agents` (1.5 KB), `finops` (2.5 KB) and `backup-dr` (2.8 KB). `CLAUDE.md` ("Progressive Disclosure") says the skill holds the essentials and the guide holds the depth; the long ones carry the depth in the skill, so it loads every time.
- 11 of 71 guides carry a "Verified against" line with a tool version. The other 60 give a reader no way to tell how old the advice is.
- Version claims in prose go stale because nothing updates them. `skills/fluxcd/SKILL.md` line 34 says "Flux v2.3+" while the examples pin Flux v2.10.0 and require `flux >= 2.9.0`. `skills/terraform/SKILL.md` line 48 puts `tfsec` first for security scanning; as far as I recall its maintainers moved that work into Trivy, which this handbook has its own skill for. I did not re-check that today.
- Renovate updates versions in `examples/`, but no annotation covers prose in `skills/` or `references/`.

**Change.**

- [ ] Add "Verified against: tool, version, date" to every guide. Add a test that prints the guides older than six months. Make it a report, not a failure.
- [ ] Add a test that compares the version in that line with the version the matching example pins, and prints the differences. Renovate moves the example; the report tells the maintainer the prose needs a look.
- [ ] Move step-by-step depth out of the nine long skills into their guides, one skill per pull request, with the eval from item 1 run before and after.
- [ ] Give `finops` and `backup-dr` a real workflow or merge them into a neighbour, by the rule in item 1.
- [ ] Fix the two stale claims named above.

**How to tell it worked.** 71 of 71 guides carry the line. The drift report runs in CI. No skill is over 500 lines. No eval score drops after a move.

#### 5. Decide what belongs in the main plugin

**When:** decide in 2.1, act in 2.1 or 3.0. **Size:** 1 hour to decide, 1 to 2 days to act.

**Problem.** The README calls this a handbook for platform engineering. About ten of the 51 commands are about the coding agent itself or about writing: `token-optimizer`, `self-improve`, `ai-governance`, `setup-agents`, `awesome-docs`, `document`, `product`, `commit`, `mcp`, `aws-profile`. They may be useful. They also take up description budget in every session (item 3), and names such as `commit`, `document` and `debug` are the ones most likely to collide with a user's other plugins. `token-optimizer` is the largest skill (40 KB) and brings a 141-file eval folder. There is no usage data, so this is a judgement, not a finding.

The directory split already groups these as `platform-devex`. This repository's own marketplace does not offer that choice: `.claude-plugin/marketplace.json` lists only the full plugin and `platform-guardrails`.

**Change.**

- [ ] Add the six domain plugins to this repository's marketplace, built from the same `scripts/directory-plugins.json`, so a user can install only Kubernetes or only security. The cost is that those plugins carry no scripts or examples; say so where they are listed.
- [ ] Use the eval table from item 1 to decide, skill by skill, whether the agent-tooling skills stay in the full plugin or live only in `platform-devex`.
- [ ] Write the scope in one sentence at the top of `CONTRIBUTING.md`, so a proposed skill can be accepted or declined against it.

**How to tell it worked.** A user can install one domain from this marketplace. The full plugin's description total fits the budget from item 3.

### Theme C: First run, and Claude and Copilot working equally well

#### 6. One install path per tool, checked on a real client

**When:** text fixes today, the rest in 2.1. **Size:** 1 hour today, half a day later.

**Problem.** Until today the install steps lived in seven documents that disagreed. Today's work merged them into `INSTALLATION.md`, which is clear and has one path per tool. What is left:

- The website home page and `docs/TEAM_ROLLOUT.md` still carry the old commands (listed under "today"). The home page is the first thing a visitor from a search engine sees.
- The commands were checked against documentation, not run. Neither Claude Code nor Copilot CLI was installed on the machine used for this review. Before today, `README.md` told users to run `cp -r examples/flux/basic-monorepo/*` (the folder is `examples/fluxcd/`) and `claude plugin install .` (not a documented form). Both were still in the README at HEAD, and no test noticed.
- The path for Copilot changed today, from "copy `.github/copilot-instructions.md`" to "install a skills folder". That is the right move, and it is also new and untested by users.

**Change.**

- [ ] Do the "today" fixes for the website and `docs/TEAM_ROLLOUT.md`.
- [ ] Make the website's install section a rendering of `INSTALLATION.md`, so there is one copy. `website/docusaurus.config.js` already builds pages from Markdown outside `website/`.
- [ ] Add a test: collect every `install.sh` flag used in a code block in `README.md`, `INSTALLATION.md`, `docs/TEAM_ROLLOUT.md` and `website/src/`, and fail if `install.sh --help` does not list it. Collect every `examples/…` path in those files and fail if it does not exist.
- [ ] Add a "Last checked" table to `INSTALLATION.md`: tool, client version, date. Fill it in by hand before each minor release, which takes about 30 minutes. This is the only check that catches a client changing its behaviour.
- [ ] In the website config, set `onBrokenLinks` to fail the build. It is `'ignore'` today.

**How to tell it worked.** The test fails when someone adds a flag that does not exist. The table has a date no older than the latest minor release for all six tools.

#### 7. Close the gaps between the Claude plugin and everything else

**When:** 2.1. **Size:** 2 to 3 days.

**Problem.** `INSTALLATION.md` now has an honest table of what only the Claude plugin has. Some of those gaps can be closed.

- The portable install is all or nothing. A render into a scratch folder produced 52 skill folders, 492 files, 3.9 MB, which `INSTALLATION.md` tells the user to commit into their own repository. The router's folder alone is 1.2 MB, because it names every guide and each named guide is copied beside it. A team that only wants the Kubernetes skills has no option.
- `.github/copilot-instructions.md` is 18,054 B. `INSTALLATION.md` calls it "a short set of baseline rules" that "Copilot applies to every chat in the repository". Every chat pays for 18 KB, and the file carries a version and a command list that are edited by hand at each release.
- Claude Code asks five settings questions when the plugin is enabled. Two of the five (`aws_profile_convention`, `github_org`) are read only by a table in the router. The other three are each read by one domain skill (`gitops_engine` by `kubescape-operator`, `primary_cloud` by `kubescape`, `required_tag_keys` by `finops`). The `gitops` skill does not read `gitops_engine`; `terraform` and `aws` do not read `primary_cloud` or `required_tag_keys`; `aws-profile` does not read `aws_profile_convention`. So the questions cost the user time and change almost nothing, and outside Claude they do not exist.

**Change.**

- [ ] Add `./install.sh --skills --domain kubernetes,security`, using the groups already in `scripts/directory-plugins.json`.
- [ ] In the portable render, make the router a short index of the other skills, not a holder of every guide.
- [ ] Cut `.github/copilot-instructions.md` to the baseline rules only, with no version and no command list. Aim for under 4 KB.
- [ ] For each setting, either use it in the skills where it obviously applies, or remove the question. Removing a setting needs a deprecation note.
- [ ] After each change, update the parity table in `INSTALLATION.md`.

**How to tell it worked.** A one-domain install writes a small fraction of the 492 files. The parity table gets shorter. The Copilot eval protocol from item 1 shows no skill behaving worse there than in Claude.

### Theme D: Trust and safety

#### 8. Say what runs, and hold the project's own CI to the rules it teaches

**When:** text today, the rest in 2.1. **Size:** 2 hours today, half a day later.

**Problem.** This project asks people to let an agent act on production clusters and cloud accounts on its advice. Small inconsistencies cost more here than elsewhere.

- `SECURITY.md` has had one commit, on 2026-05-21, and is wrong on scope and on supported versions (see "today").
- `README.md` now has a good section, "What runs on your machine" and "What never happens". Nothing tests those statements, so they can stop being true without anyone noticing.
- The handbook teaches pinning and checksums (the `zizmor`, `supply-chain` and `github-actions` skills) and bans download-and-run commands in shipped Markdown (`CLAUDE.md`). The project's own workflows download `yq` from `releases/latest` with no checksum and run `npm install -g markdownlint-cli` with no version (`.github/workflows/validate.yml` lines 283 and 236).
- The ruleset on `main` requires review by a code owner, but there is no `CODEOWNERS` file, so the rule protects nothing. The 14 Renovate merges in November show no recorded review.
- `platform-guardrails` installs hooks on six events. Two of them, before and after tool use, have no matcher, so they run on every tool call. That is reasonable for a policy gate, and it should be stated where the plugin is described.

**Change.**

- [ ] Fix `SECURITY.md` today.
- [ ] Add a test that backs each "What never happens" line in `README.md`: the main plugin folder has no hooks file and no MCP configuration, and `bash scripts/directory-scan.sh` passes on every shipped Markdown file.
- [ ] Remove or pin the two downloads in the workflows.
- [ ] Add `.github/CODEOWNERS`. With one maintainer it can be one line; item 12 suggests adding owners per domain.
- [ ] Check that the `platform-guardrails` README lists each hook, when it fires, what it reads and what it writes, and add what is missing. I did not read that README for this review.

**How to tell it worked.** `SECURITY.md`, `README.md` and the tests say the same thing. The project's own workflows pass the checks its `zizmor` skill recommends.

### Theme E: Maintainability

#### 9. One source for every list, count and version

**When:** started today by `scripts/build-commands.sh`; finish in 2.1. **Size:** 3 to 5 days.

**Problem.** One person maintains 52 skills, and most of the release effort goes into keeping copies in step.

- The version is typed into 9 files: `.claude-plugin/marketplace.json`, `.claude-plugin/plugin.json`, `.cursor/rules/platform-skills.mdc`, `.cursorrules`, `.github/copilot-instructions.md`, `CONTRIBUTING.md`, `INSTALLATION.md`, `README.md`, `plugins/platform-guardrails/.claude-plugin/plugin.json`.
- Adding one domain means editing about 12 files by hand; Task 10 of `docs/plans/2026-10-17-kubescape.md` lists them. `CONTRIBUTING.md` asks for wiki pages as well.
- The copies drift. Before today's work: 69 against 71 guides, 28 against 38 examples, "50 skills" in `INSTALLATION.md` against 52, 46 commands in a table headed 51, a repository tree in the README naming files that did not exist.
- A release takes a content pull request, then a second pull request to pin `source.sha` in the marketplace file, then a tag. Between 2026-10-18 and 10-24 there were ten patch releases (1.45.1 to 1.45.10), each with its own pin pull request.
- Four test scripts exist mostly to catch this drift, and they repeat each other's checks.

Today's `scripts/build-commands.sh` is the right pattern: it rebuilds `COMMANDS.md` from skill front matter and `scripts/directory-plugins.json`, and a `--check` mode fails the tests when the file is out of date. `COMMANDS.md` went from 132,955 B of hand-written text to 20,588 B generated.

**Change.**

- [ ] Take the version out of every file that does not need it: the two Cursor files, `.github/copilot-instructions.md`, `CONTRIBUTING.md`, and the README badge (use a badge that reads the latest GitHub release). Write the rest from `plugin.json` with one script.
- [ ] Generate the "What it covers" table in `README.md`, the plugin table in `INSTALLATION.md` and the command lists in the router from the same two sources, each with a `--check` mode.
- [ ] Remove hand-typed counts from prose. Where a count is wanted, generate it.
- [ ] Have `.github/workflows/release.yml` open the pin pull request itself after the content merge.
- [ ] Rewrite "Adding a New Domain" in `CONTRIBUTING.md` to match: add the skill, the guide, the example, one entry in `scripts/directory-plugins.json` and a changelog line; run the build scripts.
- [ ] Once the lists are generated, delete the drift checks that no longer have anything to catch.

**How to tell it worked.** A new skill needs five hand-edited files or fewer. A search for the version string finds it in three files or fewer. A release is one human pull request and a tag.

#### 10. Checks that block, and tests that run

**When:** the required check today; the rest in 2.1. **Size:** 1 hour, then half a day.

**Problem.**

- Ruleset "Main" has rules for deletion, force-push, pull requests and Copilot review, and no rule for status checks. One repository role can bypass it at all times.
- Of the 14 Renovate pull requests merged on 2026-11-03 and 11-05, 11 had a failing check when merged. "Renovate Gate / activation" failed on all 11. Two (#277 and #280) also failed "Validate / Skill Structure Checks". The Validate workflow last passed on `main` at `82fd59c` on 2026-11-03.
- `.github/workflows/validate.yml` line 49 sets `cancel-in-progress: true` for every event. When the batch was merged, nine runs on `main` were cancelled, so there is no per-commit result showing which merge broke it.
- `tests/release-consistency.sh` and `tests/validate-ci.sh` are run by no workflow and called by no other test. `CONTRIBUTING.md` asks people to run them by hand.
- Markdown lint runs but cannot fail the build.

Today's CI work fixes the two failures themselves. These steps stop the next one.

**Change.**

- [ ] Add the required status check (see "today").
- [ ] Narrow the ruleset bypass so that merging past a red check is a deliberate, visible act.
- [ ] Cancel in-progress runs for pull requests only. Let every push to `main` finish.
- [ ] Let Renovate merge its own pull requests when checks pass, and stop hand-merging batches. Group packages that must move together; the break on `main` was a Gateway API version moving ahead of the pinned Envoy Gateway.
- [ ] Run `tests/release-consistency.sh` in `.github/workflows/release.yml`. Fold `tests/validate-ci.sh` into `tests/handbook-consistency.sh`.
- [ ] Make the Renovate Gate update one issue, not open a new one each time, or remove it (see "What to remove").

**How to tell it worked.** A pull request with a failing check cannot be merged without using the bypass. `main` stays green for 30 days. The open issue list has no duplicates.

### Theme F: Reach

#### 11. Be findable, and measure use rather than stars

**When:** settings today; the website in 2.1. **Size:** 5 minutes today, 1 to 2 days later.

**Problem.**

- The repository description, homepage and topics undersell the project to anyone searching GitHub (see "today"). Someone searching for Copilot skills will not find it.
- The website has no search and its menu has two entries, References and Commands. There is no install page apart from the tabs on the home page.
- The last growth plan, `docs/plans/2026-05-30-viral-adoption-sprint.md`, aimed for "50k GitHub stars". The repository has 76. `docs/AWESOME_LIST_SUBMISSIONS.md` from the same day has six unticked items. Stars were the wrong target: they do not show whether anyone used a skill twice.

**Change.**

- [ ] Fix the description, homepage and topics today.
- [ ] On the website, add an Install page (from item 6), search, and a page per domain that names the skills in it.
- [ ] Choose three numbers and record them monthly in a small file: clones and unique visitors (GitHub keeps only 14 days of traffic, so it has to be written down), issues and discussions opened by people other than the maintainer, and pull requests from outside. If the plugin directory reports installs, add that; I do not know whether it does.
- [ ] Submit to lists and directories only after item 1 gives a number worth quoting.

**How to tell it worked.** Each of the three numbers is recorded for three months running, and the trend is visible.

#### 12. Say plainly where the handbook is deep, and close the largest gap

**When:** one sentence today; new coverage in 2.2 and later. **Size:** 10 minutes today; weeks per new domain.

**Problem.** "Developers around the world" work on more than AWS, Flux and GitHub Actions. The handbook's depth is uneven, and the README does not say so.

- GitOps: 106 KB across 12 Flux guides. Argo CD has one guide of 1,964 B and no skill of its own. The first sentence of the README says "GitOps with Flux CD and Argo CD".
- Cloud: about 62 KB of AWS guides, 7 KB for Azure, none for GCP. Among the Terraform examples, 18 files use the AWS provider, one uses `azurerm` and none uses `google`. EKS is mentioned 140 times, AKS 46, GKE 32.
- CI: GitHub Actions only. GitLab CI and Jenkins are not mentioned; Azure DevOps is mentioned once.
- Defaults in examples lean European: `eu-west-1` 44 times, `eu-central-1` 17, `Europe/Berlin` 5. That is harmless, but worth a glance when writing new examples.

A user on Argo CD or GCP who installs on the strength of the README will be let down on the first question, and is unlikely to come back.

**Change.**

- [ ] Today, add one sentence to `README.md`: where the handbook is deepest (AWS and EKS, Flux CD, GitHub Actions), where it is lighter (Azure, Argo CD), and what it does not cover yet (GCP, GitLab CI). The README's "Planned" line already lists GCP and Argo CD ApplicationSet.
- [ ] Ask users which gap to close first, in a pinned discussion. My guess is Argo CD, because the README already promises it and it needs no cloud account to test. That is a guess, not a measurement.
- [ ] `CLAUDE.md` requires that patterns be "battle-tested" in production. One maintainer cannot do that for every cloud. Invite a co-maintainer per new domain and name them in `CODEOWNERS`.
- [ ] Add each new domain with eval cases from the start (item 1).

**How to tell it worked.** The README's claims match the measured depth. The next domain is chosen from user answers and has a named owner.

---

## What I could not verify

- **No live client.** Neither `claude` nor `copilot` is installed on the machine used for this review. No install command, slash command or skill was run in a real session. Claude Code statements come from its documentation, read on 2026-12-12.
- **The description budget.** The 1% rule and the drop-least-used behaviour are from the documentation. Turning that into "about 8,000 characters" is my arithmetic, and I did not see descriptions being dropped.
- **Guide paths in the Claude plugin.** I did not confirm whether Claude Code reliably opens a bare `references/x.md` when the folder is two levels above the skill.
- **Everything about Copilot behaviour.** Another agent is checking it today: where each Copilot client reads skills, whether `copilot plugin` commands exist, what happens to `$ARGUMENTS`. I only compared this repository's files with each other.
- **Codex and Cursor claims on the website.** I could not confirm `codex skill add`, a Cursor marketplace listing, or the status of `.cursorrules` beyond what `INSTALLATION.md` now says.
- **Tessl.** I did not open the live listing. "Version 1.29.0" is what `tile.json` says.
- **The ruleset bypass.** The API shows a repository role with id 4 that can always bypass. I did not confirm which role that is.
- **tfsec.** Its move into Trivy is from memory.
- **Test suites.** I did not run `tests/handbook-consistency.sh`, `tests/validate-skill.sh` or the others, because the tree was changing. I ran `scripts/render-skills.sh` and `scripts/build-directory-plugins.sh --out` into scratch folders; both passed.
- **Content accuracy.** I read about fifteen skills and their guides for structure and consistency. I did not test their commands against real clusters.
- **A moving target.** Seven root documents were deleted and `README.md` changed twice while I was measuring. Line numbers are from 10:26 UTC and may have moved.

## How the numbers were measured

Run from the repository root. `<scratch>` is any new folder outside the repository.

| Fact | Command |
|---|---|
| Tracked files and bytes | `git ls-files \| wc -l` and `git ls-files -z \| xargs -0 cat \| wc -c` |
| Skills without "use when" | for each `skills/*/SKILL.md`, take the lines between the first two `---` and run `grep -qi 'use when'` |
| Description total | sum of the lengths of `description` and `when_to_use` in each skill's front matter |
| Skills that name no guide | `for d in skills/*/; do grep -q 'references/' $d/SKILL.md \|\| echo $d; done` |
| Guides in no directory plugin | `bash scripts/build-directory-plugins.sh --out <scratch>`, then compare `ls references/` with the `references/` folders it wrote |
| Portable install size | `bash scripts/render-skills.sh <scratch>`, then count files and bytes |
| Who references a file | `git grep -l <name> -- . ':!CHANGELOG.md' ':!plugins' ':!docs/plans'` |
| Last change to a path | `git log -1 --format=%cs -- <path>` |
| Tests that CI runs | `grep -ho 'tests/[a-z-]*\.sh' .github/workflows/*.yml \| sort -u`, then `grep -l` each remaining test name in `tests/*.sh` to see whether another test calls it |
| Ruleset, issues, merged pull requests and their checks | `gh api repos/{owner}/{repo}/rulesets`, `gh issue list`, `gh pr list --state merged`, `gh pr checks <number>` |
| Wiki state | shallow clone of the repository's `.wiki.git`, then `git log -1` and `ls` |
| Eval coverage and gains | `plugin-evals/README.md` and `plugin-evals/baseline.json` |
