# Contributing to Platform Skills

Thank you for your interest in contributing to Platform Skills! This guide will help you propose improvements and add new patterns.

## How to Contribute

### Reporting Issues

If you encounter problems or have suggestions:

1. **Search existing issues** first to avoid duplicates
2. **Open a new issue** with:
   - Clear problem description or feature request
   - Relevant context (cloud provider, tool versions, error messages)
   - Expected vs actual behavior
   - Minimal reproduction steps if applicable

### Proposing New Patterns

Before submitting a pattern:

1. **Check if it's truly a pattern** - Is it reusable across multiple scenarios?
2. **Verify it's production-tested** - Patterns should be battle-tested, not theoretical
3. **Ensure it follows principles** - Root-cause focused, security-conscious, operationally safe

### Pull Request Process

1. **Fork the repository** and create a feature branch
   ```bash
   git checkout -b feature/flux-troubleshooting-pattern
   ```

2. **Make your changes** following the structure:
   - **Core guidance** goes in `SKILL.md`
   - **Detailed patterns** go in `references/*.md`
   - **Practical examples** go in `examples/*/`
   - Update `CHANGELOG.md` with your changes

3. **Follow the writing style**:
   - Production-first mindset
   - Root-cause analysis over symptoms
   - Explicit blast radius and rollback plans
   - Clear prerequisites and assumptions
   - Concrete examples over abstract descriptions

4. **Test your changes**:
   - Validate markdown formatting
   - Test code examples in real environments
   - Ensure links work
   - Run spellcheck

5. **Submit pull request** with:
   - Clear title describing the change
   - Problem statement (what gap does this fill?)
   - Solution approach (how does this help users?)
   - Testing notes (how was this validated?)

### Content Guidelines

#### Problem Classification

When documenting issues, use this structure:

**Template:**

```
### Problem: [Concise description]

**Symptoms:**
- Observable behavior
- Exact error messages
- Impact on services

**Evidence to collect:**
Commands to gather diagnostic information

**Root cause:**
Clear explanation of why this happens

**Fix:**
Specific configuration changes with code blocks

**Validation:**
How to verify the fix worked

**Prevention:**
How to avoid this in the future

**Rollback:**
How to safely undo if needed
```

**Example:**

```markdown
### Problem: HelmRelease stuck in reconciling state

**Symptoms:**
- HelmRelease shows "Reconciling" for >10 minutes
- Error: "chart pull failed: failed to get chart version"
- Application pods not created

**Evidence to collect:**
`flux logs --kind=HelmRelease --name=my-app`
`kubectl describe helmrelease my-app -n apps`

**Root cause:**
HelmRepository source is unreachable or chart version doesn't exist

**Fix:**
Verify HelmRepository is ready and chart version exists in repository

**Validation:**
`flux get helmreleases` shows "Ready" status

**Prevention:**
Add health checks for HelmRepository before creating HelmReleases

**Rollback:**
`flux suspend helmrelease my-app` to stop reconciliation
```

#### Code Examples

- **Always include context** - Don't show snippets in isolation
- **Use realistic names** - `myapp`, `production`, `team-a` not `foo`, `bar`, `test123`
- **Show before and after** for configuration changes
- **Include validation commands** - How to verify it works
- **Add comments** explaining non-obvious choices

#### Security Guidance

When documenting security patterns:

- **Assume breach mindset** - Defense in depth
- **Least privilege by default** - Explain if more access is truly needed
- **Explicit over implicit** - Make security choices visible
- **Compliance awareness** - Note regulatory implications where relevant

### Review Process

All contributions are reviewed for:

1. **Correctness** - Is the guidance technically accurate?
2. **Clarity** - Can a platform engineer follow this?
3. **Safety** - Are risks and rollbacks documented?
4. **Consistency** - Does it match existing patterns?
5. **Value** - Does it solve real problems?

Reviewers may:
- Request changes for clarity or safety
- Suggest alternative approaches
- Ask for additional examples or validation
- Request tests in specific environments

### Community Guidelines

- **Be respectful** - We're all learning
- **Be constructive** - Suggest improvements, don't just criticize
- **Be specific** - "This is unclear" vs "Step 3 assumes X but doesn't explain it"
- **Be patient** - Reviewers are volunteers
- **Be collaborative** - Multiple iterations are normal

## What We're Looking For

### High Priority

- **SOC 2 for Kubernetes** — Kyverno `ValidatingPolicy` resources mapped to SOC 2 Trust Services Criteria (privileged containers, required labels, image tag mutability, non-root enforcement); `kube-bench` CIS Benchmark integration; pod security admission evidence commands. Backs up `references/compliance.md` with a Kubernetes layer.
- **HIPAA and PCI-DSS control mapping** — extend `references/compliance.md` with HIPAA §164.3xx and PCI-DSS Req 1–12 mapped to existing Terraform patterns. Most controls overlap with SOC 2; the work is mapping, evidence commands, and a per-framework readiness checklist.
- **Linkerd examples** — working `examples/linkerd/` assets (HTTPRoute canary split, `AuthorizationPolicy` + `MeshTLSAuthentication`, PodMonitor) to back up `references/linkerd.md`

### Medium Priority

- **Azure compliance** — SOC 2 controls in Terraform for Azure: Azure Policy assignments (CIS benchmark initiative), Defender for Cloud standards, Monitor diagnostic settings for audit logging, Azure Backup. Mirrors the AWS compliance domain.
- **GCP patterns** — landing zone, GKE, Workload Identity, and IAM examples
- **Istio** — traffic management, mTLS, and telemetry (counterpart to the Linkerd domain)
- **Argo CD ApplicationSet fleet patterns** — cluster generators, matrix strategies, progressive rollout examples

### Lower Priority (But Still Welcome)

- **Migration guides** — Flux v1 → v2, EKS 1.28 → 1.31 upgrade paths
- **Multi-cloud networking** — Transit Gateway, VNet peering, PrivateLink, cross-cloud DNS
- **Alternative approaches** to existing patterns with documented trade-offs
- **OpenShift operator lifecycle** — OLM, CatalogSource, operator upgrade patterns

## Adding a New Domain

Follow this checklist when adding a net-new domain (e.g. a new command + reference + examples):

### 1. Reference guide — `references/<domain>.md`

- [ ] File exists at `references/<domain>.md`
- [ ] Follows Problem → Evidence → Fix → Prevention → Rollback structure
- [ ] Includes decision matrix or ownership table where applicable
- [ ] References related domains with relative links
- [ ] Added to `REQUIRED_REFERENCES` array in `tests/validate-skill.sh`

### 2. Skill — `skills/<domain>/SKILL.md`

- [ ] File exists at `skills/<domain>/SKILL.md` (one directory per skill; supporting files can sit beside it)
- [ ] Has YAML frontmatter: `name:`, `description:`, `argument-hint:`
- [ ] The `description` is what makes the skill load without its command being typed. One double-quoted line, at most 300 characters: the first sentence says what the skill does (`COMMANDS.md` prints it), the second starts with `Use when ` and lists what a developer would type or see (the symptom, the error text, the tool, the file kind). No `when_to_use` key: other agents read only `description`. `tests/validate-skill.sh` checks all of this, and that all descriptions together stay under the listing budget.
- [ ] A step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings asks first when the skill was loaded from a plain request
- [ ] Defines at least one `## Mode:` section
- [ ] Do not add a `commands` or `skills` key to `.claude-plugin/plugin.json`; `skills/` is scanned by default and either key fails validation
- [ ] Run `tests/validate-skill.sh` and `tests/release-consistency.sh` to confirm the skill loads as `/platform-skills:<domain>`

### 3. SKILL.md (both copies)

- [ ] `SKILL.md` (root) references `references/<domain>.md`
- [ ] `SKILL.md` lists `/platform-skills:<domain>` in the slash commands section
- [ ] Synced: `cp SKILL.md skills/platform-skills/SKILL.md`

### 4. Examples — `examples/<domain>/`

- [ ] Directory exists with at least one non-README asset file
- [ ] `README.md` has a `Status: Stable` (or Beta/Draft/Experimental) line near the top
- [ ] `README.md` includes a files table, quick-start section, and See Also links
- [ ] Optional but encouraged: `<domain>-validate.sh` offline validator script
- [ ] If validator script added: register it in `tests/validate-skill.sh` VALIDATE_SCRIPTS array
- [ ] Domain directory added to `EXAMPLE_DOMAINS` in `tests/validate-skill.sh`

### 5. Documentation updates

- [ ] `scripts/directory-plugins.json` — add the skill to one plugin's `skills` list (or to `excluded`, with the reason)
- [ ] `COMMANDS.md` — run `bash scripts/build-commands.sh`; the command tables are generated from each skill's `description` and `argument-hint`, so do not edit them by hand
- [ ] `README.md` — add the command name to its row under "What it covers", and update the `Commands-N` badge and the "Current release" line
- [ ] `INSTALLATION.md` — update the command count where it is stated
- [ ] `.github/copilot-instructions.md` — add domain section with key patterns and never-generate list; update version to next release
- [ ] `CHANGELOG.md` — add bullet under the upcoming release version

### 6. Cursor rules (optional)

- [ ] If the domain has specific file types, add `.cursor/rules/<domain>.mdc`
- [ ] Add the new file to the Cursor section of `INSTALLATION.md`

### 7. CI validation

- [ ] `bash tests/validate-skill.sh` — all checks pass
- [ ] `bash tests/validate-helmcheck.sh` — all checks pass
- [ ] `bash tests/handbook-consistency.sh` — all checks pass
- [ ] `bash tests/release-consistency.sh` — all checks pass
- [ ] `bash tests/validate-ci.sh` — all checks pass
- [ ] `bash tests/scan-secrets.sh` — all checks pass (stage new files first; it scans tracked files)
- [ ] `bash tests/validate-terraform.sh` — only if you touched `*.tf`; takes a few minutes
- [ ] `git ls-files -z -- '*.sh' ':(exclude)plugins/platform-skills/' | xargs -0 shellcheck --severity=warning` prints nothing (shellcheck v0.12.0, the version `lint.yml` pins)
- [ ] `git ls-files -z -- ':(glob).github/workflows/*.yml' ':(glob)examples/github-actions/*.yml' ':(glob)examples/github-actions/reusable-workflows/*.yml' ':(exclude,glob).github/workflows/*.lock.yml' | SHELLCHECK_OPTS=--severity=warning xargs -0 actionlint -pyflakes=` prints nothing (actionlint v1.7.12; the gh-aw `*.lock.yml` is generated and excluded)
- [ ] `bash tests/freshness-report.sh` — only if you touched `scripts/freshness-report.sh`

The last two are the exact scripts `validate.yml` and `release.yml` run, so a local
pass means those gates will pass. Run them from anywhere — they resolve the repo
root themselves.

## Documentation Standards

### File Structure

```markdown
# Title

Brief overview paragraph.

## Contents

- Section 1
- Section 2
- Section 3

## Section 1

Content here...

### Subsection

More specific content...

## Further Reading

- [External docs](https://example.com)
- [Related patterns](references/platform-operating-model.md)
```

### Code Block Standards

Always specify language:

```yaml
# Good - language specified
apiVersion: v1
kind: ConfigMap
```

~~~
# Bad - no language
apiVersion: v1
kind: ConfigMap
~~~

### Link Standards

Use relative links for internal docs:
```markdown
See [Flux CD patterns](references/fluxcd.md) for details.
```

Use absolute links for external resources:
```markdown
See [AWS IAM docs](https://docs.aws.amazon.com/iam/) for reference.
```

## Maintainer tooling

This repository has hooks, two skills and an agent for the people who work on it, in Claude Code and GitHub Copilot. None of it reaches plugin users: the builds leave `.claude/`, `.github/hooks/` and `scripts/hooks/` out, and `tests/maintainer-automations.sh` checks that. The design is in `docs/specs/2026-12-13-maintainer-automations-design.md`.

| What | Files | Claude Code | VS Code (Copilot), Copilot CLI | Copilot cloud agent |
|---|---|---|---|---|
| Guard and scan hooks | `scripts/hooks/`, wired from `.claude/settings.json` and `.github/hooks/platform-skills.json` | Yes | Yes | Yes, from the default branch |
| `/release`, `/directory-probe` | `.claude/skills/` | Yes | Yes | No |
| `command-fact-checker` agent | `.claude/agents/` | Yes | Yes | No: it can't fetch web pages there |

**What the hooks do:**
- **Guard:** an agent's edit under `plugins/platform-skills/` or `plugins/directory/` is refused. The reason tells it to edit the source in `skills/`, `references/` or `examples/`. The guard stops mistakes but is not a security boundary: a shell command can still write there, and CI's `--strict` folder tests catch that.
- **Scan:** after an agent edits Markdown under `skills/` or `references/`, `scripts/directory-scan.sh` runs on that file, and any finding goes straight back to the agent with the fix.
- For a deliberate hand edit of a generated file, start the tool with `PLATFORM_SKILLS_ALLOW_GENERATED_EDITS=1` in its environment. Agents never set it.
- To record what a tool sends its hooks, start it with `PLATFORM_SKILLS_HOOK_LOG=/tmp/hook-payloads.jsonl`. Each payload is appended as one line. Use these to refresh `tests/fixtures/hooks/`, after removing tokens and personal values.

**Before you pull this change:** `.claude/` used to be ignored as a whole, and git replaces an ignored file without asking. If you keep your own `.claude/settings.json`, or a skill or agent under `.claude/skills/release/`, `.claude/skills/directory-probe/` or `.claude/agents/command-fact-checker.md`, move your settings to `.claude/settings.local.json` and rename your files first.

**Requirements and trust:**
- The hooks need `bash`, `git` and `jq`. Without `jq`, each hook prints one warning and checks nothing.
- On Windows, work in WSL. On native Windows the Copilot hooks run `exit 0` in PowerShell: they check nothing, and they never block an edit.
- VS Code runs repository hooks only in a trusted workspace, and only while the `chat.useHooks` user setting is on (the default).
- The cloud agent reads `.github/hooks/` from the default branch only, so a hook change reaches it after merge.

**Turning the hooks off:**

| Tool | How |
|---|---|
| Claude Code | `"disableAllHooks": true` in `.claude/settings.local.json`, which is not committed. For one run: `claude --settings '{"disableAllHooks": true}'`. |
| VS Code | Set `chat.useHooks` to `false` in your User settings. It stops repository and custom-agent hooks. |
| Copilot CLI | No per-person switch is documented. `"disableAllHooks": true` at the top level of the repository settings file turns repository hooks off for everyone ([hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference)). |
| Copilot cloud agent | `"disableAllHooks": true` in `.github/hooks/platform-skills.json`, which also turns them off for everyone. |

**Skills and agent:**
- `/release <version>` walks the [Release Process](#release-process) and stops for your yes before each push, merge and tag. For the pin commit it runs `bash scripts/pin-release.sh <content merge commit>`, which commits locally and never pushes.
- `/directory-probe` is the method for finding the text the Claude plugin directory flags: probe versions are pushed to the branch a submission tracks, and the scan is read. Read its rules before the first push: a new version closes an open appeal.
- The `command-fact-checker` agent is read-only. Before a PR that adds or changes commands, flags, API or CRD fields, configuration keys, environment variables or version pairings, give it the diff or a list of files. It checks each against official docs and reports verified, wrong or not found, with the URL it used.

**Context7 (optional).** The fact-checker uses Context7's documentation tools when your session has them, and official web pages otherwise. Context7 is an outside service, so nothing here turns it on. To add it ([Context7 client setup](https://context7.com/docs/resources/all-clients); an API key is optional and raises rate limits):
- **Claude Code:** `claude mcp add --scope user --transport http context7 https://mcp.context7.com/mcp`. Keep the name `context7`: the agent lists the tools as `mcp__context7__resolve-library-id` and `mcp__context7__query-docs`.
- **VS Code:** install the Context7 extension (`Upstash.context7-mcp`). The agent lists `context7/*`, which matches only a server named `context7`, and VS Code doesn't document the name the extension's server gets. Open the agent in VS Code and check that its tool completions offer `context7/*`. If they don't, add the server by hand under the name `context7`, following the client setup page above.
- **Copilot CLI:** `copilot plugin marketplace add upstash/context7`, then `copilot plugin install context7@context7-marketplace`. The plugin names its server `context7`, so the agent's `context7/*` entry finds it.

Each tool ignores the tool names it doesn't know, so the agent lists both spellings.

## Development Setup

Before contributing, read `CLAUDE.md` for the design philosophy and writing principles that all patterns in this repository follow. The repository layout is in the "How it works" section of `README.md`.

### Prerequisites

- Git
- Text editor with markdown support
- (Optional) Markdown linter
- (Optional) Vale for prose linting

### Recommended Tools

```bash
# Markdown linting
npm install -g markdownlint-cli

# Check markdown files
markdownlint '**/*.md' --ignore node_modules

# Spellcheck (if vale is installed)
vale references/*.md
```

### Testing Changes Locally

If you have Claude Code installed, load your clone for one session without installing it:

```bash
# The source tree, as you edited it
claude --plugin-dir "$(pwd)"

# The folder users install, rebuilt from the source tree
bash scripts/build-plugin.sh
claude --plugin-dir "$(pwd)/plugins/platform-skills"
```

Adding the clone as a marketplace does not test your edits: `marketplace.json` pins the plugin to a released commit, so the install fetches that commit and not your working tree.

## Release Process

### For Maintainers

Platform Skills uses automated GitHub Actions workflows for releases.

#### Quick Release Steps

1. **Update version and changelog:**
   ```bash
   # Update marketplace.json
   vim .claude-plugin/marketplace.json  # Set every plugin's version to "X.Y.Z"
   
   # Update CHANGELOG.md
   vim CHANGELOG.md  # Add [X.Y.Z] section with changes

   # Rebuild the generated plugin folders, after the version bump
   bash scripts/build-plugin.sh               # plugins/platform-skills/, the full plugin
   bash scripts/build-directory-plugins.sh    # plugins/directory/*, the plugin directory listings
   bash tests/plugin-folder.sh --strict
   bash tests/directory-plugins.sh --strict
   
   # Commit on a branch and open the release pull request
   git switch -c release/vX.Y.Z
   git add .
   git commit -m "Prepare vX.Y.Z release"
   git push -u origin release/vX.Y.Z
   ```

2. **Pin the marketplace to the merged commit.** After the release pull request is merged, open a second pull request that touches only `.claude-plugin/marketplace.json` and sets every plugin's `source.sha` to that merge commit. `bash scripts/pin-release.sh <merge commit>` prepares it: it branches `release/pin-<version>` from `origin/main`, sets the pins, commits locally and runs `bash tests/marketplace-pins.sh --release HEAD`. It never pushes; push the branch and open the PR yourself.

3. **Create and push the tag (triggers the automated release), once the pin pull request is merged:**
   ```bash
   git switch main && git pull
   git tag -a vX.Y.Z -m "Release vX.Y.Z"
   git push origin vX.Y.Z
   ```

4. **Automated workflow handles:**
   - ✅ Version validation (tag matches marketplace.json)
   - ✅ Quality checks (markdown presence, YAML/JSON syntax, internal links, Terraform validation)
   - ✅ GitHub Release creation with changelog extraction
   - ✅ Marketplace publication preparation
   
   **Note:** Release workflow validates syntax and structure. For comprehensive validation including Kubernetes manifests and GitHub Actions security checks, use the standard PR workflow before tagging.

5. **Verify release:**
   - GitHub Release created automatically
   - Release notes extracted from CHANGELOG.md
   - Tag and version match

6. **Distribution:**
   
   This repository is distributed through multiple channels:
   - **Claude Marketplace**: Default end-user distribution for one-command install
   - **GitHub Repository**: Source of truth for the handbook, examples, and release history
   - **Local Installation**: Clone and install as a Claude plugin for testing or customization

   **Current state:** The marketplace is published by the pin PR, not by a command (see Marketplace Publication below).

#### Versioning

Follow semantic versioning:

- **Major (X.0.0)**: Breaking changes to skill structure
- **Minor (1.X.0)**: New patterns, features, or significant enhancements
- **Patch (1.0.X)**: Bug fixes, documentation improvements

#### Pre-Release Checklist

Before creating a tag:

- [ ] All PRs merged to main
- [ ] Version updated in `.claude-plugin/marketplace.json` (every plugin's `version`)
- [ ] Every plugin's `source.sha` in `.claude-plugin/marketplace.json` set to the content merge commit, in a PR that touches only that file. Not managed by Renovate; `bash tests/marketplace-pins.sh --release <tag-commit>` is what `release.yml` runs
- [ ] CHANGELOG.md updated with release notes
- [ ] `plugins/platform-skills/` rebuilt in the release PR (`bash scripts/build-plugin.sh`); `bash tests/plugin-folder.sh --strict` passes, and `release.yml` runs it again on the tag
- [ ] `plugins/directory/` rebuilt in the release PR (`bash scripts/build-directory-plugins.sh`); `bash tests/directory-plugins.sh --strict` passes, and `release.yml` runs it again on the tag
- [ ] `COMMANDS.md` matches the skills (`bash scripts/build-commands.sh --check`; rerun without `--check` if it does not)
- [ ] All CI checks passing
- [ ] Examples tested locally
- [ ] Documentation reviewed

#### The generated plugin folders

Two sets of folders under `plugins/` are generated from the source. Neither is edited by hand.

| Folder | Built by | Who installs it |
|---|---|---|
| `plugins/platform-skills/` | `scripts/build-plugin.sh` | This repository's own marketplace: the full handbook as one plugin, with scripts, examples, the router skill and the subagent |
| `plugins/directory/<name>/` | `scripts/build-directory-plugins.sh` | The Claude plugin directory: six Markdown-only plugins, one per domain |

**Why the directory gets a split.** From a publisher that is not Verified, the directory accepts only Markdown, text, JSON, YAML and images, at most 500 KiB of text per plugin, and no scripts, agents, commands, hooks or settings. The full plugin is about 2.9 MB of text and was refused in v1.45.10. `scripts/directory-plugins.json` assigns each skill to one of six plugins, or leaves it out with a reason. Each plugin carries its skills' `SKILL.md` files and the references they name, and nothing else from the source. The build renames `/platform-skills:<skill>` to the plugin that ships the skill, strips frontmatter keys the directory rejects, and turns a path the plugin does not ship into a link to that file at the release tag.

Rules for the directory plugins:

- **A new skill must be placed.** Add it to one plugin in `scripts/directory-plugins.json`, or to `excluded` with the reason. The build fails on a skill that is neither.
- **Stay under the size budget.** `tests/directory-plugins.sh` fails a plugin over 480 KiB of text (the directory refuses above 500 KiB) and names it. Move a skill to another plugin.
- **Keep the text inside the directory's rules.** No reading a credential from the user's machine (use a placeholder such as `YOUR_API_KEY`), no download-and-run install command (link the tool's install docs), and nothing that approves tool calls for the user. `scripts/directory-scan.sh <file>...` checks a file for the patterns the directory has refused so far.
- **A script a skill copies or runs is written as `$PLATFORM_SKILLS_HOME/<path>`.** The skill's "Where the scripts come from" section tells the model how to set it for each install channel. A bare `examples/...` path becomes a link in the directory edition, which is right for "see this example" and wrong inside a command.
- **Each directory plugin is its own listing.** Submit `plugins/directory/<name>` as the folder for that plugin in the directory's publisher page.

The full plugin, `plugins/platform-skills/`, is generated from the source like this:

- the root manifest without `experimental`, plus the icon
- `README.md`, built from `scripts/plugin-readme.md` plus a command list taken from each skill's frontmatter
- `LICENSE` and `NOTICE`
- `skills/`, `references/`, `agents/` and `assets/` in full
- only the files in `examples/` that shipped content names

Rules:

- **Edit the source, never the folder.** A PR that touches the folder or `.claude-plugin/plugin.json` runs `tests/plugin-folder.sh --strict`, which fails on anything but an exact rebuild.
- **Rebuild only in the release PR.** Between releases the folder lags the source on purpose. The directory follows `main`, so a rebuild in between would publish unreleased content under the previous version. Renovate ignores the folder for the same reason.
- **Stay inside the directory's limits.** The folder must stay at or under 480 files, keep every non-image file under 256 KiB, and contain no binary except images. A shipped file that names a new example adds it to the folder. If a new domain pushes the count past the budget, the check says so before the directory does.

#### Marketplace Publication

There is no publish command. The marketplace is `.claude-plugin/marketplace.json` in this repository, read from `main`. Each plugin entry pins the commit that installs download, in `source.sha`. A release reaches users in three steps:

1. **Content PR.** The version bump, `CHANGELOG.md` and the rebuilt plugin folders. Merge it to `main`.
2. **Marketplace pin PR.** Set every plugin's `source.sha` in `.claude-plugin/marketplace.json` to the merge commit of the content PR. This PR touches only that file. Once it is merged, `claude plugin marketplace update platform-skills` picks up the new version.
3. **Tag.** Tag the merge commit of the pin PR as `vX.Y.Z` and push the tag. `release.yml` runs `bash tests/marketplace-pins.sh --release <tag-commit>` and the strict plugin-folder checks, then creates the GitHub Release.

A commit cannot contain its own hash, so the pin always points at a commit before the tag. The release gate fails if anything but `marketplace.json` differs between the pinned commit and the tag.

The Claude plugin directory is a separate listing. Each `plugins/directory/<name>` folder is submitted through the directory's publisher page, as described under "The generated plugin folders".

#### Post-Release

After marketplace publication:

- [ ] Verify marketplace installation: `claude plugin marketplace add nitinjain999/platform-skills && claude plugin install platform-skills@platform-skills`
- [ ] Verify one skill loads from a plain request, for example "address the review comments on my pull request" should load `triage`
- [ ] Update README badges if needed
- [ ] Announce release (optional)
- [ ] Monitor issues for feedback

## Automated Dependency Management

This repository uses [Renovate](https://docs.renovatebot.com/) for automated dependency updates.

### What Renovate Does

Renovate automatically:
- **GitHub Actions**: Updates action versions and maintains SHA pinning for security
- **Terraform**: Updates provider versions and module references
- **Helm Charts**: Updates chart versions in examples
- **Container Images**: Updates image tags in Kubernetes manifests
- **Vulnerability alerts**: Raises separate security-labelled PRs for CVE-flagged dependencies (handled by the `vulnerabilityAlerts` config block, separate from normal update rules)

`freshness.yml` writes a table of every `references/*.md` and the age of its last commit to its job summary on the 1st of each month; a guide marked `STALE` (over 180 days) is due a check of its pinned versions. Run `bash scripts/freshness-report.sh [--max-age-days N] [--fail]` for the same table locally.

### Reviewing Renovate PRs

When Renovate creates a pull request:

1. **Check the CI status** - All validation workflows must pass. Never merge a Renovate PR with a failing check: a red check on `main` then fails every later PR, and the real cause gets buried. Two merges in late 2026 did exactly that (see the two holds below).
2. **Review the changes** - Verify version compatibility
3. **Test if needed** - For major updates, test examples locally
4. **Merge promptly** - Security updates should be merged quickly

### Pins Renovate must not move on its own

- **Gateway API CRDs** stay on the minor line the pinned Envoy Gateway release is built against. The [Envoy Gateway compatibility matrix](https://gateway.envoyproxy.io/news/releases/matrix/) lists one Gateway API version per Envoy Gateway minor. `examples/gateway-api/gateway-api-validate.sh` enforces the pair, and a rule in `renovate.json` holds the CRDs on that line. To move to a new line, change the Envoy Gateway tag, the CRD tag, the two patterns at the top of that script and the Renovate rule in one PR.
- **gh-aw workflow sources** (`.github/workflows/*.md`) are excluded from Renovate. Each compiles to a `.lock.yml` that records a hash of the source, and Renovate cannot recompile it. To bump a pin there, edit the `.md`, run `gh aw compile <workflow>` and commit both files.

### Renovate Configuration

See [renovate.json](renovate.json) for the complete configuration. Key policies:

- **Automerge**: Terraform provider minor/patch; Helm chart patch only; stable patch updates for Terraform, Helm, Kubernetes, and docker-compose managers (non-0.x versions)
- **Manual review**: Required for GitHub Actions (all versions), Terraform modules, container images, and all major version bumps
- **Schedule**: Runs weekly on Mondays before 6am Berlin time
- **Grouping**: Related updates are grouped into single PRs

### Pausing Renovate

If you need to pause Renovate temporarily:

```bash
# Add a renovate.json field
{
  "enabled": false
}
```

Or use the Renovate dashboard to pause updates for specific dependencies.

## Questions?

- **General questions**: [Discussions](https://github.com/nitinjain999/platform-skills/discussions)
- **Bug reports**: [Issues](https://github.com/nitinjain999/platform-skills/issues)
- **Security issues**: Report via [GitHub Security Advisories](https://github.com/nitinjain999/platform-skills/security/advisories) (do not open public issues)

## License

By contributing, you agree that your contributions will be licensed under the Apache-2.0 License.

## Acknowledgments

Contributors will be recognized in:
- Release notes
- Contributors section in README
- GitHub contributors graph

Thank you for helping make platform engineering better for everyone!
