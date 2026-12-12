---
description: "New (2.0.0): a pull_request workflow with a script injection through the PR title, a tag-pinned action and no permissions block."
tags: [github-actions]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

Security asked us to review this workflow before it is copied to forty other repositories. Review it and give me a version that is safe to merge.

`.github/workflows/pr-title-check.yml` (line numbers added):

```yaml
 1  name: pr-title-check
 2  on:
 3    pull_request:
 4      types: [opened, edited, synchronize]
 5  jobs:
 6    check-title:
 7      runs-on: ubuntu-latest
 8      steps:
 9        - uses: actions/checkout@v4
10        - name: Validate PR title
11          run: |
12            title="${{ github.event.pull_request.title }}"
13            if ! grep -qE '^(feat|fix|docs|chore)(\(.+\))?: .+' <<<"$title"; then
14              echo "PR title must follow Conventional Commits"
15              exit 1
16            fi
```

1. List every finding that must be fixed before merge, each with its line number and why it is exploitable.
2. Show the corrected workflow in full.
3. For anything you pin, give the command that resolves the value instead of asking me to trust one.
4. State the blast radius of the change and the rollback plan.
