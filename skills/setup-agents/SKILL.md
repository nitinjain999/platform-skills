---
name: setup-agents
description: "Scaffold AI agent files for a repository: AGENTS.md, CLAUDE.md, Copilot and Cursor configs, from a scan and interview. Use when asked to set up agents, create AGENTS.md or CLAUDE.md, scaffold Copilot agents or Cursor rules, or review agent files. Not for policy gates: use ai-governance for that."
argument-hint: "[generate|upgrade|add|review]"
title: "Setup Agents Command"
sidebar_label: "setup-agents"
custom_edit_url: null
---

Scaffold a multi-agent AI configuration for any repo — any language, any framework.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies, ask only for what it leaves out, and ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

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
