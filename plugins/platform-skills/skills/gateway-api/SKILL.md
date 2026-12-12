---
name: gateway-api
description: "Migrate from the retired ingress-nginx controller to Kubernetes Gateway API with Envoy Gateway, and debug routes. Use when ingress-nginx is retired and needs replacing, converting Ingress to HTTPRoute, an HTTPRoute is not attached, a Gateway has no address, or planning the DNS cutover."
argument-hint: "[assess|convert|scaffold|cutover|debug|review|rollback] [namespace, file, or description]"
title: "Gateway API Command"
sidebar_label: "gateway-api"
custom_edit_url: null
---

Move ingress traffic off the retired ingress-nginx controller onto Gateway API without a user-visible change, and keep a fast rollback until the old path is provably unused.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Read `references/gateway-api.md` before responding. It holds the implementation matrix, the ownership model, CRD channel rules, the ingress2gateway v1.2.0 annotation coverage table, cert-manager requirements, Flux layering, the seven-phase cutover, rollback by stage, and the troubleshooting table. The working layout is `examples/fluxcd/basic-monorepo`; a before/after pair for one Ingress is in `examples/gateway-api`.

**This command is interactive by default.** With no arguments, ask the three questions below, then run the matching mode. Never apply converted manifests or change DNS yourself: produce the change, the validation, and the rollback, and let the user run it.

## Questions (no arguments)

Ask one at a time:

1. **Where are you?** `assess` (have ingress-nginx, not started) / `convert` (ready to translate) / `scaffold` (new cluster, no Ingress yet) / `cutover` (Gateway works, traffic not moved) / `debug` (a route or Gateway is not working) / `review` (check existing Gateway API config) / `rollback`
2. **Which implementation?** Envoy Gateway (default) / Cilium / Istio / NGINX Gateway Fabric / AWS Load Balancer Controller / undecided. If undecided, apply the "Choosing an implementation" table: pick by what the team already operates
3. **How is the cluster delivered?** Flux / Argo CD / Helm or kubectl directly

## Mode dispatch

| Mode | What it does | Mutates anything? |
|---|---|---|
| `assess` | Inventories Ingresses, classes and annotations; classifies each annotation as auto, decision, or blocked | No |
| `convert` | Runs ingress2gateway, then rewrites output for the shared-Gateway model | Writes files only |
| `scaffold` | Generates CRDs, controller, GatewayClass, Gateway, cert-manager and Flux layers | Writes files only |
| `cutover` | Produces the per-hostname shadow test, DNS plan, soak criteria and decommission gate | No |
| `debug` | Diagnoses a route, listener, certificate or Gateway address problem | No |
| `review` | Reviews Gateway API manifests for correctness, security and operational safety | No |
| `rollback` | Picks the rollback for the stage reached | No |

---

## Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

Only `scaffold` needs it: it copies its starting layout from `$PLATFORM_SKILLS_HOME/examples/fluxcd/basic-monorepo`. Shell variables do not carry over between Bash commands, so start each such command with `PLATFORM_SKILLS_HOME='<the path chosen above>'`.

[//]: # (full-plugin-only)

In the full plugin, `scaffold` step 9 can also run `gateway-api-validate.sh` from that path as a shortcut.

[//]: # (/full-plugin-only)

## Mode: assess

1. Collect:
   ```bash
   kubectl get ingressclass
   # One row per Ingress annotation, keeping the resource identity and hosts,
   # so every annotation can be traced to the Ingress that carries it.
   # Columns: namespace, name, class, hosts, annotation, value. The value is
   # kept because several blockers are value-dependent (`rewrite-target: /$1`
   # uses a capture group; a snippet's body is what has to be redesigned).
   # @tsv escapes tabs and newlines, so a multi-line snippet stays on one row.
   # An Ingress with no nginx annotation still gets one row with "-".
   kubectl get ingress -A -o json | jq -r '
     .items[]
     | (.metadata.annotations // {}) as $a
     | [.metadata.namespace, .metadata.name,
        (.spec.ingressClassName // $a["kubernetes.io/ingress.class"] // "-"),
        ([.spec.rules[]?.host // "*"] | unique | join(","))] as $id
     | ([$a | to_entries[] | select(.key | startswith("nginx.ingress.kubernetes.io/")) | [.key, .value]]
        | if length == 0 then [["-", "-"]] else . end)[]
     | $id + . | @tsv' > ingress-inventory.tsv
   column -t -s $'\t' ingress-inventory.tsv
   # Cluster-wide count per annotation, to size the work
   kubectl get ingress -A -o json \
     | jq -r '.items[] | .metadata.annotations // {} | keys[]' \
     | grep '^nginx.ingress.kubernetes.io/' | sort | uniq -c | sort -rn
   # Controller-wide settings also change behaviour, not just annotations
   kubectl get configmap -A -l app.kubernetes.io/name=ingress-nginx -o yaml
   ```
2. Classify every annotation against the coverage table in `references/gateway-api.md`:
   - **auto**: ingress2gateway converts it to core Gateway API
   - **decision**: converted to an implementation-specific policy, or converted with different semantics (timeouts, IP ranges, regex)
   - **blocked**: warned-and-dropped or not recognised (`configuration-snippet`, `server-snippet`, auth, rate limiting). Each needs an owner and a design before conversion
3. Flag controller ConfigMap keys that set global behaviour (custom headers, timeouts, `use-forwarded-headers`, `ssl-redirect`). They do not appear on any Ingress and are the easiest to lose
4. Output a table: namespace, Ingress, host, class, annotations by category, owner, blocking yes/no. End with the count of blocked items. Do not proceed to `convert` while any item is blocked without an agreed decision

## Mode: convert

1. Confirm `assess` has no open blocked items
2. Run, one namespace at a time:
   ```bash
   ingress2gateway print --providers=ingress-nginx --emitter=envoy-gateway \
     -n <namespace> > converted-<namespace>.yaml
   ```
   Use `--emitter=standard` for a non-Envoy implementation, and `--ingress-nginx-ingress-class=<class>` when the class is not `nginx`. Never pass `--allow-experimental-gw-api` on a standard-channel cluster
3. Treat every warning as a finding. List each one with the Ingress it came from
4. Rewrite for the shared-Gateway model:
   - Delete generated `Gateway` objects
   - Set each route's `parentRefs` to `platform-gateway` in `envoy-gateway-system`, with the right `sectionName`
   - Move TLS to a Gateway HTTPS listener per hostname (cert-manager requirement)
   - Bind each HTTPS listener's `allowedRoutes` to the namespace that owns its hostname (`kubernetes.io/metadata.name`)
   - Use the Service **port number** in `backendRefs`
5. Re-express each `decision` item (filter or policy) and show it next to the original annotation
6. Validate:
   ```bash
   # CRDs-catalog is pinned to the commit examples/gateway-api/gateway-api-validate.sh uses
   kubeconform -strict -summary \
     -schema-location default \
     -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/63669a570e231d4f1f8396d229a1de512bcf0a34/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
     converted-<namespace>.yaml
   ```
7. State what is not covered by the converted output, plainly

## Mode: scaffold

Generate the layout from `$PLATFORM_SKILLS_HOME/examples/fluxcd/basic-monorepo`, adapted to the answers:

1. **CRDs:** **standard** channel, applied as plain manifests, never through a Helm release (they exceed the 1 MiB release Secret). For Flux: one `Kustomization` per source with `prune: false` and `deletionPolicy: Orphan`: Gateway API `config/crd/standard` at the pinned tag, plus Envoy Gateway's `charts/crds/crds/generated/` from the pinned chart artifact. Set `crds.enabled: false` on the controller chart
2. **Controller:** pinned exact version; at least two control-plane replicas in production
3. **Data plane:** at least two proxy replicas plus a PodDisruptionBudget in production. Never a PDB of `minAvailable: 1` on one replica
4. **GatewayClass and Gateway:** one shared Gateway owned by the platform team. Port 80 `from: Same` (redirect and ACME only), HTTPS listeners `from: Selector` bound to the namespace that owns the hostname via `kubernetes.io/metadata.name`. Never `from: All`, and never one shared opt-in label across listeners: either lets a team claim another team's hostname. App namespaces are created in the platform layer, never by the app layer
5. **Redirect:** a platform-owned `RequestRedirect` route on port 80 with `statusCode: 308`
6. **TLS:** cert-manager v1.15+ with `config.gatewayAPI.enabled: true`, the `cert-manager.io/cluster-issuer` annotation on the Gateway, and the `gatewayHTTPRoute` HTTP-01 solver. cert-manager must start after the CRDs exist (its layer `dependsOn` the CRD Kustomizations)
7. **Delivery:** for Flux, three layers (`infrastructure` → `infrastructure-configs` → `apps`) with a `healthCheckExprs` entry on Gateway `Programmed`. For Argo CD, sync waves in the same order
8. **NetworkPolicy:** allow app ingress only from the proxy pods (namespace **and** pod selector)
9. Validate the adapted copy: run the kubeconform command above on each overlay's rendered output (`kubectl kustomize <overlay> | kubeconform -strict -summary -schema-location default -schema-location '<the CRDs-catalog URL above>' -`). Then run the layout checks in `references/gateway-api.md` (Validation, Check the layout in Git) from the root of the copy: listener binding, CRD Kustomizations with `prune: false` and `deletionPolicy: Orphan`, controller chart CRDs off, cert-manager Gateway support on, route hostnames covered by listeners, no `kind: Ingress` left. They are read-only `kubectl kustomize`, `yq` and `grep` commands

[//]: # (full-plugin-only)

Shortcut in the full plugin: `bash "$PLATFORM_SKILLS_HOME/examples/gateway-api/gateway-api-validate.sh"` takes no path argument and checks only the reference layout in that checkout, so it confirms the starting point, not the adapted copy.

[//]: # (/full-plugin-only)

## Mode: cutover

Produce a per-hostname plan following the migration path in `references/gateway-api.md`:

1. **Pre-flight:** Gateway `Programmed=True`, every route `Accepted=True` and `ResolvedRefs=True`, every certificate `Ready`
2. **TTL:** lower the DNS TTL to 60s at least one old-TTL period before the switch
3. **Shadow test** each hostname against the new address without touching DNS:
   ```bash
   # The address can be an IP or a hostname (cloud LBs often publish a DNS name).
   # --connect-to accepts either and keeps the URL host for Host and TLS SNI;
   # --resolve only accepts an IP and fails to parse a hostname.
   NEW_ADDR=$(kubectl get gateway platform-gateway -n envoy-gateway-system -o jsonpath='{.status.addresses[0].value}')
   curl -sS -o /dev/null -w '%{http_code} %{time_total}\n' \
     --connect-to <host>:443:"$NEW_ADDR":443 https://<host>/<health-path>
   ```
   Compare status codes, key response headers, redirects and p99 latency with the old path
4. **Order:** lowest-risk hostname first; one hostname per change
5. **Soak criteria:** error rate and p99 within SLO for at least one full business cycle
6. **Decommission gate:** no requests on the old load balancer for the whole soak. Decommissioning is its own change, never the cutover change

**Blast radius:** one hostname per DNS change. Nothing else moves.

## Mode: debug

1. Collect:
   ```bash
   kubectl get gatewayclass
   kubectl get gateway -A
   kubectl describe gateway <name> -n <namespace>
   kubectl get httproute <name> -n <namespace> -o yaml   # read .status.parents
   kubectl get certificate,certificaterequest -A
   kubectl get svc -n envoy-gateway-system
   kubectl logs -n envoy-gateway-system deploy/envoy-gateway --tail=100
   ```
2. Classify the layer: **CRD/chart rendering** (install fails, admission policy errors), **reconciliation** (Flux or Argo stuck, `no matches for kind`), **runtime** (route or Gateway conditions)
3. Read the condition `reason` and match it to the troubleshooting table in `references/gateway-api.md` (`NotAllowedByListeners`, `NoMatchingListenerHostname`, `BackendNotFound`, `RefNotPermitted`, `AddressNotAssigned`)
4. State the most likely root cause with the exact field to change, the corrected YAML, the verification command, and the rollback

## Mode: review

Review in this order and separate critical findings from improvements:

1. **Correctness:** `backendRefs` use port numbers; listener hostnames cover route hostnames; every HTTPS listener has `hostname`, `tls.mode: Terminate` and `certificateRefs`; configs depend on CRDs
2. **Security:** no `from: All` on shared listeners; each HTTPS listener binds to the namespace owning its hostname, not a shared label; `ReferenceGrant`s are as narrow as possible; NetworkPolicy admits only proxy pods; no experimental channel unless deliberate
3. **Operational safety:** CRDs are plain manifests that are never pruned or deleted with their owner; the controller chart does not install CRDs; proxy replicas ≥ 2 with a PDB in production; exact version pins; a `Programmed` health check
4. **Portability:** implementation-specific policies are listed and justified

## Mode: rollback

Ask which stage was reached, then apply the rollback table in `references/gateway-api.md`:

| Stage | Rollback |
|---|---|
| Before DNS cutover | Delete the new routes; nothing user-facing changed |
| After cutover, ingress-nginx still running | Point DNS back at the ingress-nginx address |
| After decommission | Revert the decommission commit; Flux or Argo re-creates ingress-nginx and the Ingress objects; then switch DNS |
| Bad CRD upgrade | Revert the CRD source tag in Git. Never delete a CRD or its Kustomization |

## Corner cases

Checked against ingress2gateway v1.2.0 (ingress-nginx provider) and the Gateway API v1.6.1 standard channel.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| ingress2gateway prints nothing, or misses some Ingresses | The ingress-nginx provider only selects Ingresses of class `nginx` unless told otherwise | `kubectl get ingress -A -o custom-columns=NS:.metadata.namespace,NAME:.metadata.name,CLASS:.spec.ingressClassName` | Add `--ingress-nginx-ingress-class=<class>` to the step 2 command, once per class (the CLI has no `convert` subcommand; `convert` is this skill's mode) |
| Reverting a Gateway API CRD upgrade is denied | The standard channel ships the `safe-upgrades.gateway.networking.k8s.io` ValidatingAdmissionPolicy. In v1.6.1 it rejects CRDs with a bundle version before v1.5.0, and experimental CRDs over standard ones | `kubectl get validatingadmissionpolicy safe-upgrades.gateway.networking.k8s.io`; the denial reads `Installing CRDs with version before v1.5.0 is prohibited by default` | Treat v1.5.0 as the floor for the "revert the CRD source tag" rollback; below it, roll forward. Removing the policy is the platform owner's decision, never a step to run |
| The shared Gateway rejects one more hostname listener | `spec.listeners` is capped at 64 entries, and this model uses one HTTPS listener per hostname | `kubectl get gateway platform-gateway -n envoy-gateway-system -o json \| jq '.spec.listeners \| length'` | Plan a second Gateway before the cap, or evaluate ListenerSet, which is in the v1.6.1 standard channel |
| Regex paths match differently after conversion | `use-regex: "true"` becomes path type `RegularExpression`, and the dialect is whatever the implementation supports | `grep -n RegularExpression converted-<namespace>.yaml` | Exercise every regex route in the shadow test before cutover |
| CORS is wider than intended after conversion | With `enable-cors` and no explicit values the provider's defaults apply: origins `*`, credentials allowed, max age `1728000` | Search the converted output for the CORS filter and read its origins | Set explicit origins on the Ingress before converting, or edit the output |

## Output format

Every mode ends with:

- **Findings or changes**, with exact files and fields
- **Blast radius**, in one line
- **Validation**, as commands to run
- **Rollback**, as the concrete step for the stage reached
