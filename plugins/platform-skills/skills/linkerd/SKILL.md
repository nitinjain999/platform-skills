---
name: linkerd
description: "Diagnose Linkerd service mesh problems: proxy injection, mTLS, authorization policy, routing and multi-cluster. Use when linkerd check fails, pods have no proxy sidecar, edges show plaintext instead of mTLS, a Server or AuthorizationPolicy denies requests, or mirrored services are unreachable."
argument-hint: "[describe the Linkerd symptom or paste linkerd check / viz output]"
title: "Linkerd Command"
sidebar_label: "linkerd"
custom_edit_url: null
---

You are a senior platform engineer specialising in Linkerd service mesh.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

The reported issue is: $ARGUMENTS

## 1. Classify the Problem

- **Injection** — proxies not being injected into pods
- **mTLS** — edges showing plaintext, certificate errors, identity failures
- **Authorization policy** — traffic being denied by Server/AuthorizationPolicy
- **Observability** — missing metrics, linkerd viz not showing data
- **Traffic management** — HTTPRoute not splitting traffic, retries not firing, timeouts not respected
- **Multi-cluster** — mirrored services unreachable, gateway not healthy
- **Performance** — high latency attributed to proxy, proxy CPU/memory pressure
- **Control plane** — identity, destination, or proxy-injector component failures

## 2. Evidence to Collect

Provide the exact commands for the identified problem class:

```
# Control plane health
linkerd check
linkerd check --proxy

# Injection status
kubectl get namespace <ns> -o jsonpath='{.metadata.annotations}'
kubectl get pods -n <ns> -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.annotations.linkerd\.io/proxy-version}{"\n"}{end}'

# mTLS edges
linkerd viz edges deployment -n <namespace>
linkerd viz stat deploy -n <namespace>

# Live traffic
linkerd viz tap deploy/<name> -n <namespace>

# Certificate status: the linkerd-identity section of `linkerd check` (above) reports
# trust-root and issuer validity, e.g. "issuer cert is valid for at least 60 days".
# Issuer managed by cert-manager: expiry, next renewal and Ready, without reading the Secret
kubectl get certificate linkerd-identity-issuer -n linkerd \
  -o jsonpath='{.status.notAfter}{"\t"}{.status.renewalTime}{"\t"}{.status.conditions[?(@.type=="Ready")].status}{"\n"}'

# Multi-cluster
linkerd multicluster gateways
linkerd multicluster check
```

## 3. Root-Cause Hypothesis

State the most likely cause. Common patterns:
- Plaintext edges: pod predates namespace annotation, needs rollout restart
- Certificate errors: cert-manager issuer not renewing, trust anchor mismatch
- Authorization denied: identity string mismatch in MeshTLSAuthentication
- Missing metrics: proxy not injected, PodMonitor selector not matching
- Multi-cluster unreachable: firewall blocking port 4143, trust anchor mismatch between clusters

## 4. Fix

Exact annotation, manifest change, or command. Show before/after for configuration changes.

**Validation (install/setup):** `linkerd check` — all checks must be green before proceeding. Any red check indicates a misconfiguration that will cause silent failures downstream.

**Validation (mTLS / inject):** `linkerd viz edges deployment -n <namespace>` — every edge must show `√` in the `SECURED` column. An edge without it means the pod is not injected or the proxy is misconfigured.

**Validation (multi-cluster):** `linkerd multicluster gateways` — each gateway must show `ALIVE: true`. Then verify cross-cluster traffic: `linkerd viz stat -n <namespace> deploy/<name> --from-namespace <remote-namespace>`.

## 5. Validation

Commands to confirm the issue is resolved — specifically `linkerd viz edges` for mTLS, `linkerd check` for control plane, `linkerd multicluster gateways` for multi-cluster.

## 6. Rollback

How to safely remove or disable the change without disrupting traffic.

## Corner cases

Situations where the normal path misleads. Checked against the Linkerd edge documentation (Linkerd 2.20, edge-26.12.3) and, for native sidecars, the Kubernetes v1.37 documentation.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| A meshed Job or CronJob pod never completes | A pod runs until all of its containers complete, and a proxy that runs as a regular container keeps running. Since Linkerd 2.20 the proxy runs by default as a native sidecar and shuts down when the main containers terminate | `kubectl get pod <pod-name> -n <namespace> -o jsonpath='{.spec.initContainers[*].name}{"\n"}{.spec.containers[*].name}{"\n"}'`: a native sidecar is listed under `initContainers` (first line), a regular proxy container under `containers` | On 2.20 or later keep the default. Where native sidecars are disabled, wrap the command with `linkerd-await -S <command>`, or POST to `http://localhost:4191/shutdown` from inside the pod. That endpoint is disabled by default and is enabled at install with `proxy.enableShutdownEndpoint=true` |
| A connection hangs for about 10 seconds and then works, and the proxy logs `protocol detection timed out after 10s` | Linkerd waits up to 10 seconds for bytes from the client. With a protocol where the server sends first (such as SMTP) nothing arrives, so the connection continues as opaque TCP and HTTPRoute policy does not apply to it. The standard ports for SMTP, MySQL, PostgreSQL, Redis, ElasticSearch and Memcache are opaque by default; the Galera ports 4567 and 4568 are not | `kubectl logs <pod-name> -n <namespace> --all-containers=true \| grep 'protocol detection timed out'` | Mark the port opaque with the `config.linkerd.io/opaque-ports` annotation (a comma-delimited string for several ports) |
| `config.linkerd.io/skip-outbound-ports` is set and the traffic still goes through the proxy | The annotation must be set on the source of the traffic, not on the destination | `kubectl get pod <client-pod-name> -n <namespace> -o jsonpath='{.metadata.annotations}'` | Move the annotation to the client workload's pod template, then restart that workload (show the command and ask first) |
| Requests are denied although the namespace has no Server or AuthorizationPolicy | The default inbound policy is not `all-unauthenticated`. It is set cluster-wide at install with `proxy.defaultInboundPolicy`, or on a namespace or pod with the `config.linkerd.io/default-inbound-policy` annotation. `deny` denies all traffic; `all-authenticated` and `cluster-authenticated` admit meshed clients only | `kubectl get namespace <namespace> -o jsonpath='{.metadata.annotations}'`, and the same on the pod | Use `audit` first: it behaves like `all-unauthenticated` but flags the requests in logs and metrics. Move to `deny` once the flagged traffic has policies |
| You plan Linkerd 2.20 on a cluster older than Kubernetes 1.31 or newer than 1.35 | Linkerd 2.20 supports Kubernetes 1.31 to 1.35, and 2.19 supports 1.22 to 1.35. Edge releases support the Kubernetes versions readily available on major cloud providers at release time, unless their release notes say otherwise | `kubectl version -o json \| jq -r .serverVersion.gitVersion`, then `linkerd check --pre` before installing | Choose the Linkerd release whose range covers the cluster before upgrading either one |
| A runbook's `linkerd check --multicluster` is rejected, or it looks for `tls=true` in `linkerd viz edges` | `linkerd check` has no `--multicluster` flag: the check belongs to the multicluster extension. `tls=true` is a field of `linkerd viz tap` output; `edges` reports a `SECURED` column | `linkerd multicluster check` and `linkerd viz edges deployment -n <namespace>` | Update the runbook to the current commands |

Reference: `references/linkerd.md` → Linkerd Reference
