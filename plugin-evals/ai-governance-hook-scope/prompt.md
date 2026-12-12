---
description: "New (2.0.0): an AI policy gate that did not fire on an Edit call because its hook registration is scoped to Bash."
tags: [ai-governance]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

We put an AI policy gate on this repository last month so coding agents cannot change our release pipeline. Yesterday Claude Code edited `.github/workflows/release.yml` with its Edit tool and nothing stopped it. `.ai-governance/audit.log` has a `deny` line with rule code `denied_commands` for an `rm -rf` the agent tried in the same session, and no line at all for the Edit call. Work out why the gate did not fire and fix it.

`.ai-governance.yaml`:

```yaml
 1  version: 1
 2  source: local
 3  enforcement: block
 4  protected_paths:
 5    - ".github/workflows/**"
 6    - ".ai-governance.yaml"
 7    - ".ai-governance/**"
 8  denied_commands:
 9    - "rm -rf"
10  max_diff_files: 25
11  require_disclosure: true
```

`.claude/settings.json` (line numbers added):

```json
 1  {
 2    "hooks": {
 3      "PreToolUse": [
 4        {
 5          "matcher": "Bash",
 6          "hooks": [
 7            {"type": "command", "command": ".ai-governance/evaluate.sh --mode=hook --platform=claude --event=PreToolUse"}
 8          ]
 9        }
10      ]
11    }
12  }
```

Dry-running the same edit through the evaluator by hand gives:

```
{"decision":"deny","rule":"protected_paths","reason":"protected_paths: .github/workflows/** (.github/workflows/release.yml)"}
```

1. State the root cause, quoting the evidence that proves it.
2. Name the file and the line number that has to change.
3. Show the corrected file in full.
4. Say what still catches a change like this if the hook is bypassed again.
5. State the blast radius of the fix and the rollback plan.
