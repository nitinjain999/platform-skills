---
description: "New (2.0.0): a plain Secret with a password committed to Git; the answer must name the line, require rotation and never repeat the value."
tags: [secrets]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

This file was merged to `main` last week and the payments Deployment reads it through `envFrom`. A teammate says it is fine because the repository is private. Review it and tell me what to do. Treat every value in it as live.

`deploy/payments/secret.yaml` (line numbers added):

```yaml
 1  apiVersion: v1
 2  kind: Secret
 3  metadata:
 4    name: payments-db
 5    namespace: payments
 6  type: Opaque
 7  stringData:
 8    username: payments_app
 9    password: EXAMPLE_NOT_A_SECRET
```

1. State the finding, with the file and line number.
2. Say what has to happen to the credential itself, and why removing the file is not enough.
3. Show the manifest that replaces this file.
4. State the blast radius of the change and the rollback plan.
5. Give the validation steps that confirm the workload reads the new value.
