---
applyTo: "**"
---

# Maintainer tooling in this repository

Hooks enforce two rules from `CLAUDE.md` in Copilot and Claude Code (`scripts/hooks/`, wired from `.github/hooks/platform-skills.json` and `.claude/settings.json`):

- An edit under `plugins/platform-skills/` or `plugins/directory/` is refused: build scripts generate those folders, and only a release PR rebuilds them. Edit the source in `skills/`, `references/` or `examples/`. Don't reach those folders another way, such as through the shell, and never set `PLATFORM_SKILLS_ALLOW_GENERATED_EDITS`: it is for a person's deliberate hand edit.
- After an edit to Markdown under `skills/` or `references/`, `scripts/directory-scan.sh` runs and reports findings. Fix each one before going on.

Maintainer skills: `/release`, `/directory-probe`. Agent: `command-fact-checker`. See `CONTRIBUTING.md`, "Maintainer tooling".
