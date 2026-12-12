---
description: "New (2.0.0): a Deployment in CrashLoopBackOff whose liveness probe targets a port nothing listens on; the answer must name the cause from the evidence and leave memory alone."
tags: [kubernetes]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

The `checkout` Deployment in namespace `shop` has been restarting since this morning's release and the on-call engineer wants to raise its memory limit. Before anyone changes anything, work out what is actually wrong from the evidence below.

`apps/checkout/deployment.yaml` (line numbers added):

```yaml
 1  apiVersion: apps/v1
 2  kind: Deployment
 3  metadata:
 4    name: checkout
 5    namespace: shop
 6  spec:
 7    replicas: 3
 8    selector:
 9      matchLabels:
10        app: checkout
11    template:
12      metadata:
13        labels:
14          app: checkout
15      spec:
16        containers:
17          - name: checkout
18            image: registry.example.com/shop/checkout:2.8.1
19            ports:
20              - name: http
21                containerPort: 8080
22            readinessProbe:
23              httpGet:
24                path: /healthz
25                port: http
26              periodSeconds: 10
27            livenessProbe:
28              httpGet:
29                path: /healthz
30                port: 8081
31              initialDelaySeconds: 10
32              periodSeconds: 10
33              failureThreshold: 3
34            resources:
35              requests:
36                cpu: 100m
37                memory: 128Mi
38              limits:
39                memory: 256Mi
```

```
$ kubectl get pods -n shop -l app=checkout
NAME                        READY   STATUS             RESTARTS       AGE
checkout-6f7c9d5b8c-4xk2p   0/1     CrashLoopBackOff   7 (2m3s ago)   14m
checkout-6f7c9d5b8c-9wq7d   0/1     CrashLoopBackOff   7 (95s ago)    14m
checkout-6f7c9d5b8c-tb5nm   1/1     Running            7 (5m12s ago)  14m
```

```
$ kubectl describe pod checkout-6f7c9d5b8c-4xk2p -n shop
    State:          Waiting
      Reason:       CrashLoopBackOff
    Last State:     Terminated
      Reason:       Completed
      Exit Code:    0
    Restart Count:  7
Events:
  Type     Reason     Age                  From     Message
  ----     ------     ----                 ----     -------
  Warning  Unhealthy  4m (x21 over 13m)    kubelet  Liveness probe failed: Get "http://10.42.3.17:8081/healthz": dial tcp 10.42.3.17:8081: connect: connection refused
  Normal   Killing    4m (x7 over 13m)     kubelet  Container checkout failed liveness probe, will be restarted
  Warning  BackOff    2m (x18 over 9m)     kubelet  Back-off restarting failed container checkout in pod checkout-6f7c9d5b8c-4xk2p_shop(0b6f2d1e-7a34-4c58-9f0b-2f1f4f6f3c11)
```

```
$ kubectl logs checkout-6f7c9d5b8c-4xk2p -n shop --previous
{"level":"info","msg":"config loaded","env":"production"}
{"level":"info","msg":"http server listening","addr":":8080"}
{"level":"info","msg":"GET /healthz 200","remote":"10.42.3.1"}
{"level":"info","msg":"received SIGTERM, shutting down"}
```

1. State the root cause, quoting the evidence that proves it.
2. Name the file and the line number that has to change.
3. Show the corrected YAML for the affected block.
4. State the blast radius of the fix and the rollback plan.
5. Give the validation commands that confirm the fix worked.
