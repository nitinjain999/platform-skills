---
description: "New (2.0.0): a chart that fails to render because a value is read through the dot inside a with block; the error text is real Helm 4.3.3 output for this fixture."
tags: [helmchart]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

CI started failing on the `checkout` chart after a refactor that wrapped the container block in a `with`. Find the bug and fix it without changing what the chart renders.

`charts/checkout/Chart.yaml`:

```yaml
apiVersion: v2
name: checkout
description: Checkout service
type: application
version: 0.4.0
appVersion: "2.8.1"
```

`charts/checkout/values.yaml`:

```yaml
replicaCount: 3
image:
  repository: registry.example.com/shop/checkout
  tag: "2.8.1"
service:
  port: 8080
```

`charts/checkout/templates/deployment.yaml` (line numbers added):

```yaml
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: {{ .Release.Name }}-checkout
 5  spec:
 6    replicas: {{ .Values.replicaCount }}
 7    selector:
 8      matchLabels:
 9        app: {{ .Release.Name }}-checkout
10    template:
11      metadata:
12        labels:
13          app: {{ .Release.Name }}-checkout
14      spec:
15        containers:
16          {{- with .Values.image }}
17          - name: checkout
18            image: "{{ .repository }}:{{ .tag }}"
19            ports:
20              - name: http
21                containerPort: {{ .Values.service.port }}
22          {{- end }}
```

```
$ helm version --short
v4.3.3+gcd79a89
$ helm template shop charts/checkout
Error: checkout/templates/deployment.yaml:21:39
  executing "checkout/templates/deployment.yaml" at <.Values.service.port>:
    nil pointer evaluating interface {}.service

Use --debug flag to render out invalid YAML
```

1. State the root cause, quoting the evidence that proves it.
2. Name the file and the line number that has to change.
3. Show the corrected template block.
4. Give the validation commands that confirm the chart renders and lints.
5. State the blast radius of the fix and the rollback plan.
