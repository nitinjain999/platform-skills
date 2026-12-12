---
name: setup-agents
description: "Scaffold AI agent files for a repository: AGENTS.md, CLAUDE.md, Copilot and Cursor configs, from a scan and interview. Use when asked to set up agents, create AGENTS.md or CLAUDE.md, scaffold Copilot agents or Cursor rules, or review agent files. Not for policy gates: use ai-governance for that."
argument-hint: "[generate|upgrade|add|review]"
title: "Setup Agents Command"
sidebar_label: "setup-agents"
custom_edit_url: null
---

Scaffold a multi-agent AI configuration for any repo — any language, any framework.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

> **Policy, not config:** to control what these tools are *allowed to do* once configured (protected paths, dangerous commands, a merge-time backstop), use `/platform-skills:ai-governance`.

Reference index: `references/setup-agents.md` — read this first. It routes to mode-specific files.

## Modes

- **generate** — fresh setup: ranked scan, interview, roster decision, generate all files
- **upgrade** — re-scan, read metadata from last session, git-diff, patch what's stale
- **add** — add one new agent without re-running the full interview
- **review** — quality check on 6 dimensions, output options at end

## Interactive wizard (no args)

```
What do you need?
  generate — fresh setup
  upgrade  — patch what's stale since last update
  add      — add one new agent
  review   — quality check, no writes
```

Then load the appropriate reference file and follow its steps exactly.

## Closing

After any mode: offer to log non-obvious findings with `/platform-skills:self-improve log`.

## Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| Windsurf rules exist, but the scan reports no Windsurf target | Detection and `verify-agents.sh` look only for `.windsurfrules`. Windsurf's current form is `.devin/rules/*.md`, and it still imports the legacy `.windsurf/rules/*.md` and `.windsurfrules` (Windsurf docs, fetched 2026-12-12) | `git ls-files .windsurfrules .windsurf/rules .devin/rules` | Tell the user which form the repository uses. Ask before writing `.windsurfrules` beside a rules directory, because both would load |
| `CLAUDE.md` exists, but is not recognised as a generated target | It came from Claude Code's `/init` or was written by hand, so it has no `## Agent Context` section | `grep -n '^## Agent Context' CLAUDE.md` prints nothing | Treat it as hand-authored: keep its content, add the section, never replace the file |
| Claude follows the generated `CLAUDE.md` poorly | The file is long. Claude Code's guidance is under 200 lines per `CLAUDE.md`; longer files reduce adherence (memory docs, v2.1.346) | `wc -l CLAUDE.md` | In `review`, report the count and move instructions that concern part of the codebase into path-scoped rules |
| The `github` server from `.mcp.json` is not available in the session | Claude Code has an approval step for servers that come from `.mcp.json` | `claude mcp get github` shows its status | Tell the user to approve the server in their own session. Never approve it for them |
