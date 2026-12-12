---
name: cert-manager
description: "Preview: issue, renew and debug TLS certificates on Kubernetes with cert-manager. Use when a Certificate is not Ready, an ACME challenge stays pending, a site shows an expired or wrong certificate, or you need a Let's Encrypt issuer or a renewal. Not for mesh mTLS: use linkerd for that."
argument-hint: "[debug|issuer|certificate|review|renew] [certificate name and namespace, error text or manifest path]"
title: "cert-manager Command"
sidebar_label: "cert-manager"
custom_edit_url: null
---

# cert-manager Command

Preview in 2.0.0: a first draft, checked against the cert-manager v1.21 documentation on 2026-12-12 but not yet exercised against a live cluster. Report problems as issues.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Issue, renew and debug TLS certificates on Kubernetes with cert-manager. Written for the developer whose Certificate is not Ready, or whose site shows an expired or wrong certificate.

Input: `$ARGUMENTS`

## Activation

```
/platform-skills:cert-manager debug        # a Certificate that is not Ready, a pending challenge, a wrong or expired certificate
/platform-skills:cert-manager issuer       # an ACME Issuer or ClusterIssuer: HTTP-01 or DNS-01, staging first, no static keys
/platform-skills:cert-manager certificate  # a Certificate, or the Ingress or Gateway settings that create one
/platform-skills:cert-manager review       # findings by severity in existing Issuer and Certificate manifests
/platform-skills:cert-manager renew        # expiry across the cluster, a safe forced renewal, checks afterwards
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. debug       — a Certificate is not Ready, a challenge is pending, or the site shows the wrong certificate
  2. issuer      — write an ACME Issuer or ClusterIssuer (HTTP-01 or DNS-01), staging first
  3. certificate — write a Certificate, or make an Ingress or a Gateway request one
  4. review      — read Issuer and Certificate manifests and report findings by severity
  5. renew       — check expiry across the cluster and force a renewal safely

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected):
- **debug**: `Certificate name and namespace, and what you see (Ready False, the browser error, or the kubectl describe output)?`
- **issuer**: `HTTP-01 or DNS-01? For HTTP-01: Ingress class or Gateway name. For DNS-01: which DNS provider and zone, and which cloud runs the cluster?`
- **certificate**: `Which hostnames, which namespace, and what terminates TLS: an Ingress, a Gateway, or the workload itself?`
- **review**: `Path to the manifests, or paste them.`
- **renew**: `One certificate (name and namespace), one namespace, or the whole cluster? Why now (expiry, key exposure, changed issuer)?`

---

## Rules for every mode

- Read `references/cert-manager.md` before responding.
- Start with read-only commands: `kubectl get`, `kubectl describe`, `cmctl status certificate`. `kubectl describe` and its events come first; controller logs are verbose and come last.
- Show every command that changes the cluster (`kubectl apply`, `kubectl delete`, `kubectl annotate`, `kubectl rollout restart`, `cmctl renew`, a Helm values change) with its blast radius, verification and rollback, then stop and wait for a yes. Manifests belong in Git and reach the cluster through the team's GitOps flow.
- Never print or paste a private key. `tls.key` and the ACME account key stay in their Secrets. Reading a certificate's names and dates is enough for every diagnosis here.
- DNS-01 access comes from workload identity. Never write an access key, a client secret or a service account key into an issuer.
- `YOUR_EMAIL`, `YOUR_PROJECT_ID`, `YOUR_SUBSCRIPTION_ID`, `YOUR_IDENTITY_CLIENT_ID` and `YOUR_HOSTED_ZONE_ID` are placeholders. Ask for the real values; do not guess them.
- Do not write install commands. cert-manager is installed from <https://cert-manager.io/docs/installation/helm/> and `cmctl` from <https://cert-manager.io/docs/reference/cmctl/#installation>. If `cmctl` is missing, stop, link that page, and continue with `kubectl` alone.

---

## Mode: debug

**Triggers:** Certificate not Ready, Ready False, challenge pending, order pending, certificate expired, wrong certificate, NET::ERR_CERT, issuer not ready, self check failed, rate limited

Answer in the handbook's shape: **Problem, Evidence to collect, Common causes, Fix, Prevention, Rollback.** Collect evidence before proposing a fix.

Steps:
1. Walk the chain `Certificate -> CertificateRequest -> Order -> Challenge` from the top and stop at the first resource that is not healthy. Order and Challenge exist only for ACME issuers.

   | Step | Read-only command | What to read |
   |---|---|---|
   | 1. Certificate | `kubectl describe certificate shop-example-com -n shop` | Conditions `Ready` and `Issuing`, their Reason and Message, `status.lastFailureTime`, and the events naming the CertificateRequest |
   | 2. CertificateRequest | `kubectl describe certificaterequest <name> -n shop` | Conditions `Approved`, `Denied`, `Ready`, `InvalidRequest`; the `Issuer Ref`; the event naming the Order |
   | 3. Issuer | `kubectl describe clusterissuer letsencrypt-prod` (or `issuer -n shop`) | Condition `Ready` and its Message: account or network errors appear here |
   | 4. Order | `kubectl describe order <name> -n shop` | `State` and `Reason`, and the events naming each Challenge and its domain |
   | 5. Challenge | `kubectl get challenges -n shop`, then `kubectl describe challenge <name> -n shop` | `State`, `Reason`, `Presented`, `Processing`: solver and DNS provider errors appear here |

   `cmctl status certificate shop-example-com -n shop` prints the same chain in one output: the Certificate with its CertificateRequest, Secret, Issuer, Order and Challenges, their conditions and events.

2. Match what you found. Full runbooks: `references/cert-manager.md` → Troubleshooting.

   | Symptom | Layer | Usual cause |
   |---|---|---|
   | No Certificate exists for the Ingress or Gateway | Source | Annotation missing, no `tls` block with a `secretName`, a listener cert-manager skips, or Gateway API support not enabled |
   | CertificateRequest not Ready, message names the issuer | Issuer | `issuerRef` name or kind wrong (kind defaults to `Issuer`), or the issuer's `Ready` is False |
   | Challenge reason `Waiting for http-01 challenge propagation: failed to perform self check GET request` | Challenge, HTTP-01 | The challenge URL is not reachable on port 80 from the internet or from inside the cluster; 404 from the wrong ingress class; NAT loopback or split-horizon DNS |
   | Challenge reason `Waiting for dns-01 challenge propagation` that never clears, or a DNS provider error in the events | Challenge, DNS-01 | The identity lacks permission on the zone, the wrong zone was detected, or cert-manager queries a resolver that cannot see the TXT record |
   | Order or CertificateRequest failed with a rate limit message; `Issuing` False with `status.lastFailureTime` set | ACME server | Too many certificates or failed validations against the production server. cert-manager retries after 1 to 32 hours |
   | Certificate is Ready but the site shows another certificate | Serving | The Ingress or Gateway references a different Secret or namespace, the controller serves a default certificate because the Secret is missing, or the Secret was made or copied by hand and no Certificate manages it |
   | Certificate expired while cert-manager was running | Renewal | Renewal failed and nobody saw it: read `Issuing`, `status.lastFailureTime` and `status.renewalTime` |

3. Propose one fix with blast radius, verification and rollback, and wait for a yes before any mutating command. To retry a failed issuance now: `cmctl renew` (see `renew`). To retry a stuck Order after the configuration is fixed, delete that Order; cert-manager creates a new one.

4. Verify on what users see, not only on `Ready=True`: the certificate the endpoint serves.

   ```bash
   # Read-only: save what the endpoint serves to a local file, then read the
   # certificate's names, issuer and dates from that file
   openssl s_client -connect shop.example.com:443 -servername shop.example.com </dev/null > served-cert.txt
   openssl x509 -in served-cert.txt -noout -subject -issuer -dates -ext subjectAltName
   ```

→ **Next:** routing, listener and HTTPRoute faults go to `/platform-skills:gateway-api`; DNS resolution and reachability checks to `/platform-skills:linux`; anything outside certificates to `/platform-skills:debug`.

## Mode: issuer

**Triggers:** ClusterIssuer, Issuer, Let's Encrypt, ACME, HTTP-01, DNS-01, staging, wildcard, Route 53, Cloud DNS, Azure DNS

Steps:
1. Choose the challenge type.

   | Scenario | Recommended | Reason |
   |---|---|---|
   | Public hostnames, port 80 reachable from the internet | HTTP-01 | No DNS provider access needed |
   | Wildcard names such as `*.example.com` | DNS-01 | HTTP-01 cannot be used to issue wildcard certificates |
   | Private or internal endpoints, or port 80 closed | DNS-01 | HTTP-01 validation only happens on port 80 |

2. Choose the scope. A `ClusterIssuer` can be referenced from any namespace and uses ambient (workload identity) credentials by default. An `Issuer` serves one namespace and does not use ambient credentials unless the controller runs with `--issuer-ambient-credentials`, which the cert-manager documentation does not recommend.

3. Write the staging issuer first (`https://acme-staging-v02.api.letsencrypt.org/directory`), issue one test Certificate from it, and only then write the production issuer (`https://acme-v02.api.letsencrypt.org/directory`) with its own `privateKeySecretRef`. Staging certificates are not trusted by browsers; they prove the flow without spending production rate limits.

   Fields: `spec.acme.server`, `email` (`YOUR_EMAIL`), `privateKeySecretRef.name` (cert-manager creates and fills that Secret) and `solvers`, with `http01.ingress.ingressClassName` or `http01.gatewayHTTPRoute.parentRefs`. Manifests: `references/cert-manager.md` → ACME issuers: staging first.

4. For DNS-01, give the cert-manager controller a workload identity scoped to the one zone, then use the provider block with no key in it: `route53: {}` on EKS, `cloudDNS.project` on GKE, `azureDNS` with `managedIdentity.clientID` on AKS. Manifests and the permissions each needs: `references/cert-manager.md` → DNS-01 with workload identity. The identity itself is created with `/platform-skills:aws`, `/platform-skills:gcp` or `/platform-skills:azure`.

5. Verify (read-only): `kubectl get clusterissuer` shows `READY True`; if not, `kubectl describe clusterissuer letsencrypt-staging`.

**Blast radius:** a new issuer changes nothing until a Certificate references it. Changing `server` on an issuer in use moves every Certificate that references it to the other ACME server at its next issuance. **Rollback:** revert the manifest; issued certificates stay valid until they expire.

## Mode: certificate

**Triggers:** Certificate, dnsNames, secretName, Ingress TLS, cert-manager.io/cluster-issuer, Gateway listener, certificateRefs, renewBefore, rotationPolicy

Pick how the Certificate comes to exist:

| What terminates TLS | Do this | cert-manager then |
|---|---|---|
| An Ingress | Annotate it with `cert-manager.io/cluster-issuer: letsencrypt-prod` (or `cert-manager.io/issuer`) and give `spec.tls` the hosts and a `secretName` | Creates a Certificate named after `tls.secretName` in the Ingress's namespace |
| A Gateway | Enable Gateway API support in the controller configuration (`config.gatewayAPI.enabled: true`), annotate the **Gateway**, and give each HTTPS listener a `hostname`, `tls.mode: Terminate` and a `certificateRefs` name | Creates a Certificate named after the Secret, in the Gateway's namespace, with `dnsNames` from `hostname` |
| The workload itself, or anything else | Write a Certificate | Stores the key pair in `spec.secretName` in the Certificate's namespace |

A Certificate needs `spec.secretName`, `spec.issuerRef` (`name`, `kind`, `group: cert-manager.io`; kind defaults to `Issuer`, so set `ClusterIssuer` explicitly) and at least one identity (usually `spec.dnsNames`). Start on `letsencrypt-staging` and switch to `letsencrypt-prod` after one successful issuance. `spec.privateKey` takes `algorithm` (`RSA`, `ECDSA` or `Ed25519`), `size` and `rotationPolicy` (`Always` is the default since v1.18.0: a new key at every issuance). Manifest and defaults: `references/cert-manager.md` → Certificates.

Leave `duration` and `renewBefore` unset unless there is a reason: cert-manager renews two thirds of the way through the issued certificate's lifetime, and some issuers only issue a set duration. Verify with `kubectl get certificate -n shop` (`READY True`) and `cmctl status certificate shop-example-com -n shop`.

**Blast radius:** switching `issuerRef`, `dnsNames` or `duration` triggers a reissue and overwrites the Secret, and a staging certificate on a live hostname shows browser errors. **Rollback:** revert the manifest; cert-manager reissues from the previous issuer.

→ **Next:** Gateway, listener and HTTPRoute design: `/platform-skills:gateway-api`.

## Mode: review

**Triggers:** review issuer, review certificate, audit cert-manager, is this issuer safe

Read the manifests (no question needed) and report findings by severity, each with the file, the field, why it matters and the fix.

| Severity | Finding | Why |
|---|---|---|
| High | A DNS-01 solver with a static key (`accessKeyIDSecretRef`, `serviceAccountSecretRef`) | A long-lived credential that can rewrite DNS; use workload identity |
| High | A wildcard in `dnsNames` whose only matching solver is `http01` | It can never be issued |
| High | A TLS Secret copied into other namespaces, by hand or by a sync job | Every copy widens who can read the private key, and a hand copy is not renewed |
| High | `--issuer-ambient-credentials` enabled | Anyone who can create an Issuer can use the controller's cloud identity |
| Medium | The production ACME server in test, preview or CI environments | Burns shared production rate limits; use staging there |
| Medium | `rotationPolicy: Never` | The same private key is reused at every renewal |
| Medium | `renewBefore` close to `duration`, or shorter than the 32-hour maximum retry delay | Constant reissuing, or no time to retry a failed renewal before expiry |
| Medium | `cnameStrategy: Follow` on a zone that is not delegated | cert-manager follows any CNAME it finds for the challenge name |
| Low | `issuerRef` without `kind` when a ClusterIssuer is meant | Kind defaults to `Issuer`; the request waits for an issuer that does not exist |

## Mode: renew

**Triggers:** renew certificate, certificate expiring, force renewal, rotate private key, expiry report

Steps:
1. Report expiry (read-only). `status.notAfter` is the expiry and `status.renewalTime` is when cert-manager will renew.

   ```bash
   kubectl get certificates --all-namespaces \
     -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,SECRET:.spec.secretName,NOT_AFTER:.status.notAfter,RENEWAL:.status.renewalTime'
   ```

   A `RENEWAL` time in the past means renewal is failing: switch to `debug` for that Certificate.

2. Ask before forcing anything. Show the command and wait for a yes.

   ```bash
   # Mutating: one certificate
   cmctl renew shop-example-com --namespace=shop
   # Mutating: every certificate in one namespace
   cmctl renew --namespace=shop --all
   ```

   **Blast radius:** a new certificate is requested from the issuer and the Secret is overwritten once it is signed; with `rotationPolicy: Always` the private key changes too, so every consumer that does not reload the Secret keeps serving the old pair. Each forced renewal counts against the ACME server's limits, so `--all` with `--all-namespaces` is proposed only with the count of certificates stated and compared with those limits. **Rollback:** none. The previous certificate is not revoked and stays valid until it expires, but the Secret holds the new pair.

   Never delete the Secret to force a renewal: the cert-manager documentation names that as not recommended and gives `cmctl renew` as the way.

3. Check afterwards: a new CertificateRequest reaches `Ready True`, the Certificate shows `Ready True` with a later `status.notAfter`, and the endpoint serves the new dates (the `openssl` check in `debug`).

→ **Next:** where the certificate's Secret is consumed outside the cluster or stored elsewhere: `/platform-skills:secrets`.

## Output format

**debug:** Problem, Evidence (the command and the line that shows it), Cause, proposed Fix with blast radius, verification and rollback, Prevention. **issuer** and **certificate:** the manifest, where it goes in Git, the verification command, blast radius and rollback. **review:** the findings table by severity, then corrected manifests. **renew:** the expiry table, the proposed command and the three checks.

## Reference

Full guidance: `references/cert-manager.md`

- Gateway and HTTPRoute problems: `/platform-skills:gateway-api`
- DNS and connectivity checks: `/platform-skills:linux`
- Mesh mTLS certificates: `/platform-skills:linkerd`
- Secret storage and syncing: `/platform-skills:secrets`
- Cloud identity for DNS-01: `/platform-skills:aws`, `/platform-skills:azure`, `/platform-skills:gcp`

---

After completing this task, offer to log errors and learnings with `/platform-skills:self-improve log`, and run it only after the user says yes.
