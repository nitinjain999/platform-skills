# cert-manager Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user to run in their own terminal.

Preview in 2.0.0: a first draft, checked against the cert-manager v1.21 documentation on 2026-12-12 but not yet exercised against a live cluster. Report problems as issues.

Issue, renew and debug TLS certificates on Kubernetes with cert-manager. The interactive workflow is `/platform-kubernetes:cert-manager`.

**Verified against:** the cert-manager documentation for v1.21, read from the cert-manager/website repository (supported releases on 2026-12-12: 1.21 and 1.20; latest patch v1.21.3, released 2026-10-23; this handbook pins v1.21.2), API versions `cert-manager.io/v1` and `acme.cert-manager.io/v1`, and the Let's Encrypt pages on rate limits, challenge types and the staging environment, all fetched on 2026-12-12. Version-sensitive claims are marked inline.

## Scope and conventions

Issuers and Certificates are manifests in Git, delivered by the team's GitOps flow (`/platform-gitops:gitops`). The cloud identity a DNS-01 solver uses is created with `/platform-cloud-ops:aws`, `/platform-cloud-ops:azure` or `/platform-cloud-ops:gcp`. Mesh mTLS certificates belong to `/platform-kubernetes:linkerd`.

- `YOUR_EMAIL`, `YOUR_PROJECT_ID`, `YOUR_SUBSCRIPTION_ID`, `YOUR_IDENTITY_CLIENT_ID` and `YOUR_HOSTED_ZONE_ID` are placeholders. Everything else is an example value (`shop.example.com`, namespace `shop`, ingress class `nginx`, Gateway `public`).
- Commands are marked **read-only** or **mutating**. A mutating command carries its blast radius and rollback, and is run only after the cluster's owner confirms it.
- No command here prints a private key. `tls.key` and the ACME account key stay in their Secrets.
- Install cert-manager from the [Helm installation page](https://cert-manager.io/docs/installation/helm/) and `cmctl` from the [cmctl installation section](https://cert-manager.io/docs/reference/cmctl/#installation). This guide contains no install commands.

## How issuance works

**Problem:** a Certificate says `Ready False` and nothing explains why. The explanation is one or two resources further down a chain that cert-manager builds for you.

```
Ingress or Gateway (optional) -> Certificate -> CertificateRequest -> Order -> Challenge
                                                                      (ACME issuers only)
```

| Resource | Created by | Read | Meaning |
|---|---|---|---|
| Certificate | You, or cert-manager from an annotated Ingress or Gateway | Conditions `Ready` and `Issuing`; `status.notAfter`, `status.renewalTime`, `status.lastFailureTime` | `Ready True`: the Secret holds a valid, current certificate. `Issuing False` with `lastFailureTime` set: the last attempt failed terminally |
| CertificateRequest | cert-manager, when a Certificate is created, changed or due for renewal | Conditions `Approved`, `Denied`, `Ready`, `InvalidRequest` | One signing request sent to the issuer. Issuer configuration errors and issuer responses appear here |
| Issuer, ClusterIssuer | You | Condition `Ready` | Whether the ACME account is registered and the server reachable |
| Order | cert-manager, for ACME issuers | `status.state`, `status.reason`, `status.authorizations` | One request to the ACME server. An Order cannot be changed, only replaced |
| Challenge | cert-manager, one per DNS name in the Order | `status.state`, `status.reason`, `status.presented`, `status.processing` | Proof of control of one name. Final states: `valid`, `invalid`, `expired`, `revoked` |

A Challenge is scheduled, presented with the configured solver (`status.presented` becomes true), and then **self-checked**: cert-manager itself confirms that the HTTP path or the TXT record is visible before it asks the ACME server to validate. A failing self-check is retried every 10 seconds, without limit, until the configuration is fixed or the Order is deleted.

```bash
# Read-only: the whole chain for one Certificate
kubectl describe certificate shop-example-com -n shop
kubectl describe certificaterequest <name-from-the-certificate-events> -n shop
kubectl describe order <name-from-the-certificaterequest-events> -n shop
kubectl get challenges -n shop
kubectl describe challenge <name> -n shop

# Read-only: the same chain in one output, with conditions and events
cmctl status certificate shop-example-com -n shop
```

`kubectl describe` and its events are the first tool. The cert-manager documentation advises against starting with controller logs: they are verbose and only needed when the steps above explain nothing.

**What happens after a failure.** Ephemeral failures (a network error) are retried on the same CertificateRequest within about 5 minutes. A terminal failure (the issuer marked the request failed, for example on a rate limit, or an approver denied it) is retried with a new CertificateRequest after an exponentially increasing delay of 1 to 32 hours by default (controller flags `--certificate-request-minimum-backoff-duration` and `--certificate-request-maximum-backoff-duration`). `cmctl renew` retries at once.

## ACME issuers: staging first

**Problem:** a team tests its first issuer against the production ACME server, a typo makes every validation fail, and the hostname is locked out of new orders before the real launch.

Write two ClusterIssuers. Prove the flow on staging, then switch one Certificate's `issuerRef` to production.

```yaml
# Staging: its roots are not in browser trust stores, and its limits are generous
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-staging
spec:
  acme:
    server: https://acme-staging-v02.api.letsencrypt.org/directory
    email: YOUR_EMAIL
    privateKeySecretRef:
      name: letsencrypt-staging-account-key   # created and filled by cert-manager
    solvers:
      - http01:
          ingress:
            ingressClassName: nginx
```

The production issuer is the same manifest with the name `letsencrypt-prod`, the server `https://acme-v02.api.letsencrypt.org/directory` and its own account key Secret, `letsencrypt-prod-account-key`.

```bash
# Read-only verification
kubectl get clusterissuer
kubectl describe clusterissuer letsencrypt-staging
```

| Choice | Use | Reason |
|---|---|---|
| `ClusterIssuer` | Platform-owned issuers shared by namespaces | Cluster scoped; only platform administrators should be able to create one. Uses ambient credentials by default |
| `Issuer` | One team's namespace | Can only be referenced from its own namespace. Does not use ambient credentials by default |

The account key Secret is the identity at the ACME provider. If it is lost, a new account can issue for the same domains, but certificates issued by the old account can no longer be revoked. Its storage and backup belong to `/platform-security:secrets`.

`spec.acme.profile` selects an ACME certificate profile where the server offers one. The field exists in cert-manager v1.18.0 and later; older versions reject it with `strict decoding error: unknown field "spec.acme.profile"`.

### Let's Encrypt limits that matter

| Limit | Production | Staging |
|---|---|---|
| New orders per account | 300 every 3 hours | 1500 per 3 hours |
| New certificates per registered domain | 50 every 7 days | 30000 per second |
| New certificates per exact set of identifiers | 5 every 7 days, refilling 1 every 34 hours | 30000 per week |
| Authorization failures per identifier per account | 5 per hour | 200 per hour |

A certificate can carry up to 100 identifiers. Every rate limit error response includes a `Retry-After` header. Another ACME server has its own limits: read its documentation.

## HTTP-01 solvers

HTTP-01 validation only happens on port 80, and it cannot be used to issue wildcard certificates. Use DNS-01 for wildcards and for endpoints the internet cannot reach.

| Solver | Field | What cert-manager does |
|---|---|---|
| Ingress | `http01.ingress.ingressClassName` (added in cert-manager 1.12) | Creates a temporary solver Pod, Service and Ingress with that class |
| Gateway API | `http01.gatewayHTTPRoute.parentRefs` | Creates a temporary HTTPRoute attached to the referenced Gateway, which must have a listener on port 80. cert-manager does not edit the Gateway |

```yaml
# Solver block for Gateway API (inside spec.acme.solvers)
- http01:
    gatewayHTTPRoute:
      parentRefs:
        - name: public
          namespace: gateway-system
          kind: Gateway
```

The Gateway solver needs Gateway API support enabled (see Ingress and Gateway API). If the Certificate is in another namespace than the Gateway, the port 80 listener must allow routes from it; the cert-manager example uses `allowedRoutes.namespaces.from: All`. Routing design belongs to `/platform-kubernetes:gateway-api`.

When the ACME server can reach the challenge URL but cert-manager cannot (NAT loopback, split-horizon DNS, separate public and private ingress), the solver option `waitInsteadOfSelfCheck: 30s` (cert-manager v1.21.0 and later, on an `http01` or `dns01` solver) skips the self-check and waits that long after presenting the challenge.

## DNS-01 with workload identity

**Problem:** the DNS provider's access key sits in a Secret next to the issuer. Anyone who can read that Secret can rewrite the zone, and the key never expires.

```yaml
# ❌ Static key: a long-lived credential in the cluster
- dns01:
    route53:
      region: eu-west-1
      accessKeyIDSecretRef:
        name: route53-credentials
        key: access-key-id

# ✅ Ambient credentials from workload identity: nothing to store or rotate
- dns01:
    route53: {}
```

Ambient credentials are used for `ClusterIssuer` resources only, by default, so that a user who may create an Issuer cannot borrow the controller's identity. The controller flag `--issuer-ambient-credentials` lifts that; the cert-manager documentation does not recommend it.

| Cloud | Identity the controller needs | Permission, scoped to the one zone | Solver block |
|---|---|---|---|
| AWS (EKS) | EKS Pod Identity: an IAM role associated with the `cert-manager` ServiceAccount in namespace `cert-manager`, then a restart of the cert-manager Deployment. IRSA is the alternative | `route53:GetChange`, `route53:ChangeResourceRecordSets`, `route53:ListResourceRecordSets`, `route53:ListHostedZonesByName` | `route53: {}` |
| Google Cloud (GKE) | A Google service account that the Kubernetes ServiceAccount may impersonate: `roles/iam.workloadIdentityUser` for member `serviceAccount:YOUR_PROJECT_ID.svc.id.goog[cert-manager/cert-manager]`, and the annotation `iam.gke.io/gcp-service-account` on the ServiceAccount (Helm value `serviceAccount.annotations`) | A Cloud DNS role on the project. The cert-manager example uses `roles/dns.admin` and says it is chosen for convenience | `cloudDNS.project`, with no `serviceAccountSecretRef` |
| Azure (AKS) | A managed identity with a federated credential whose subject is `system:serviceaccount:cert-manager:cert-manager`, and the Helm value `podLabels` set to `azure.workload.identity/use: "true"` | `DNS Zone Contributor` on the DNS zone | `azureDNS` with `managedIdentity.clientID` |

The Route 53 policy from the cert-manager documentation, with the zone resource narrowed as that page suggests:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    { "Effect": "Allow", "Action": "route53:GetChange", "Resource": "arn:aws:route53:::change/*" },
    {
      "Effect": "Allow",
      "Action": ["route53:ChangeResourceRecordSets", "route53:ListResourceRecordSets"],
      "Resource": "arn:aws:route53:::hostedzone/YOUR_HOSTED_ZONE_ID",
      "Condition": { "ForAllValues:StringEquals": { "route53:ChangeResourceRecordSetsRecordTypes": ["TXT"] } }
    },
    { "Effect": "Allow", "Action": "route53:ListHostedZonesByName", "Resource": "*" }
  ]
}
```

The `ListHostedZonesByName` statement can be removed when the solver sets the optional `hostedZoneID`.

```yaml
# Google Cloud DNS (inside spec.acme.solvers)
- dns01:
    cloudDNS:
      project: YOUR_PROJECT_ID
---
# Azure DNS (inside spec.acme.solvers)
- dns01:
    azureDNS:
      hostedZoneName: example.com
      resourceGroupName: dns-prod
      subscriptionID: YOUR_SUBSCRIPTION_ID
      environment: AzurePublicCloud
      managedIdentity:
        clientID: YOUR_IDENTITY_CLIENT_ID
```

**Blast radius of the identity:** it can change TXT records (on AWS, with the condition above) or every record (the Google and Azure roles named here) in the zone it is scoped to. Scope it to one zone, never to the account, project or subscription. **Verification:** `kubectl describe clusterissuer` shows `Ready True`, and a staging Certificate for one name reaches `Ready True`. **Rollback:** remove the role binding or association; issued certificates stay valid until they expire, renewals then fail.

Two controller flags change how the DNS-01 self-check resolves names: `--dns01-recursive-nameservers` (a comma-separated list of `host:port`) and `--dns01-recursive-nameservers-only`. For a zone whose `_acme-challenge` name is delegated by CNAME to another zone, the solver takes `cnameStrategy: Follow`. With that setting cert-manager follows any CNAME it finds for the challenge name, so leave it off for zones that are not delegated.

## Certificates

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: shop-example-com
  namespace: shop
spec:
  secretName: shop-example-com-tls   # created in the same namespace
  dnsNames:
    - shop.example.com
  issuerRef:
    name: letsencrypt-prod
    kind: ClusterIssuer              # defaults to Issuer when omitted
    group: cert-manager.io
  privateKey:
    algorithm: ECDSA
    size: 256
    rotationPolicy: Always
```

| Field | Default | Notes |
|---|---|---|
| `spec.duration` | 90 days | Minimum 1 hour. Some issuers only issue a set duration, so the issued lifetime can differ |
| `spec.renewBefore`, `spec.renewBeforePercentage` | Renewal two thirds of the way through the issued lifetime | Minimum effective `renewBefore` is 5 minutes, and `duration` must be greater than `renewBefore` |
| `spec.privateKey.algorithm` | Optional | `RSA`, `ECDSA` or `Ed25519` |
| `spec.privateKey.size` | 2048 for RSA, 256 for ECDSA | RSA: 2048, 4096, 8192. ECDSA: 256, 384, 521. Ignored for Ed25519 |
| `spec.privateKey.rotationPolicy` | `Always` since v1.18.0 (`Never` before) | `Always`: a new key at every issuance, written to the Secret only after the certificate is signed. `Never`: the key is reused |
| `spec.issuerRef.kind` | `Issuer` | Set `ClusterIssuer` explicitly |

cert-manager reissues when the Secret is missing or corrupt, when the key or the names in it no longer match the Certificate, when the issuer on the Secret differs from the Certificate's, when renewal is due, and when one of these spec fields changes: `commonName`, `dnsNames`, `ipAddresses`, `uris`, `emailAddresses`, `subject`, `isCA`, `usages`, `duration`, `issuerRef`.

Deleting a Certificate does not delete its Secret unless the controller runs with `--enable-certificate-owner-ref`. A removed Certificate therefore leaves a certificate that is still served and no longer renewed.

## Ingress and Gateway API

```yaml
# Ingress fragment: the annotation and the TLS block are what cert-manager reads
metadata:
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod   # or cert-manager.io/issuer
spec:
  tls:
    - hosts:
        - shop.example.com               # becomes the certificate's names
      secretName: shop-example-com-tls   # the Certificate is named after this, in the Ingress's namespace
```

For a Gateway, cert-manager needs Gateway API support switched on. It has been available without a feature gate since cert-manager 1.15, but it is off until this Helm value is set:

```yaml
config:
  apiVersion: controller.config.cert-manager.io/v1alpha1
  kind: ControllerConfiguration
  gatewayAPI:
    enabled: true
```

The Gateway API CRDs must exist before cert-manager starts. If they were installed later, restart the controller (**mutating**, brief pause in issuance, no effect on served certificates): `kubectl rollout restart deployment cert-manager -n cert-manager`.

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: public
  namespace: gateway-system
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
spec:
  gatewayClassName: envoy-gateway
  listeners:
    - name: http
      port: 80
      protocol: HTTP
    - name: https-shop
      hostname: shop.example.com
      port: 443
      protocol: HTTPS
      tls:
        mode: Terminate
        certificateRefs:
          - name: shop-example-com-tls
```

cert-manager skips a listener unless all of these hold:

| Listener field | Requirement |
|---|---|
| `hostname` | Not empty |
| `tls.mode` | `Terminate`. `Passthrough` is not supported |
| `tls.certificateRefs` name | Not empty |
| `tls.certificateRefs` kind and group | If set: `Secret` and `core` |
| `tls.certificateRefs` namespace | If set: the Gateway's own namespace |

The Certificate and its Secret are created in the Gateway's namespace. The annotation `cert-manager.io/issuer` requires the Issuer to be in that namespace too.

## Renewal

```bash
# Read-only: expiry and planned renewal for every Certificate
kubectl get certificates --all-namespaces \
  -o custom-columns='NAMESPACE:.metadata.namespace,NAME:.metadata.name,SECRET:.spec.secretName,NOT_AFTER:.status.notAfter,RENEWAL:.status.renewalTime'
```

A 90-day certificate is renewed at day 60 by default, which leaves 30 days to notice a failing renewal. A `RENEWAL` time in the past means renewal is failing now.

```bash
# Mutating: request a new certificate for one Certificate
cmctl renew shop-example-com --namespace=shop
# Mutating: every Certificate in one namespace
cmctl renew --namespace=shop --all
```

`cmctl renew` also takes `-l` or `--selector` for a label query, and `-A` or `--all-namespaces` together with `--all` for the whole cluster.

**Blast radius:** each renewal is a new order at the issuer. The Secret is overwritten when the new certificate is signed; with `rotationPolicy: Always` the private key changes, and a consumer that does not reload the Secret keeps serving the old pair. Against Let's Encrypt, the same set of names can be issued 5 times in 7 days, and one account can open 300 orders in 3 hours: count the Certificates before proposing `--all`. **Verification:** a new CertificateRequest with `Ready True`, a later `status.notAfter`, and the new dates on the endpoint. **Rollback:** none. The previous certificate is not revoked and stays valid until it expires.

```bash
# Read-only. Under "Certificate chain": s: subject, i: issuer, v: NotBefore and NotAfter (OpenSSL 3).
# "Verify return code": 0 is ok; 10 is expired, 62 means the name is not in the certificate.
openssl s_client -connect shop.example.com:443 -servername shop.example.com -verify_hostname shop.example.com </dev/null
```

Do not delete the Secret to rotate a key: the cert-manager documentation names that as not recommended and gives `cmctl renew` as the way. If an issuance is stuck and `cmctl renew` does not move it, deleting the latest CertificateRequest is the documented last resort; the worst outcome is a duplicate issuance.

## Review checklist

| Severity | Finding | Fix |
|---|---|---|
| High | Static DNS provider key in a solver (`accessKeyIDSecretRef`, `serviceAccountSecretRef`) | Workload identity, see above |
| High | Wildcard name with only an `http01` solver | Add a `dns01` solver for that name |
| High | TLS Secret copied to other namespaces | One Certificate per namespace that serves the name, or terminate TLS in one place |
| High | `--issuer-ambient-credentials` on the controller | Remove it; use a ClusterIssuer the platform team owns |
| Medium | Production ACME server in test or preview environments | Staging issuer there |
| Medium | `rotationPolicy: Never` | `Always`, unless a consumer pins the key and that is documented |
| Medium | `renewBefore` under the 32-hour maximum retry delay, or close to `duration` | Leave the default, or keep days of slack |
| Medium | `cnameStrategy: Follow` on a zone that is not delegated | Remove it |
| Low | `issuerRef` without `kind` where a ClusterIssuer is meant | Set `kind: ClusterIssuer` |
| Low | Many unrelated hostnames in one Certificate | Split: one failing name blocks the rest |

## Troubleshooting

| Layer | Typical symptom | Start with |
|---|---|---|
| Source | No Certificate appears for an Ingress or Gateway | Problem 1 |
| Issuer | CertificateRequest waits; issuer not Ready | Problem 2 |
| Challenge, HTTP-01 | Challenge pending on the self-check | Problem 3 |
| Challenge, DNS-01 | Challenge pending on propagation, or a provider error | Problem 4 |
| ACME server | Rate limited | Problem 5 |
| Serving | Certificate Ready, site shows another or an expired one | Problem 6 |

### Problem 1: no Certificate is created for an Ingress or a Gateway

**Symptoms:** the Ingress or listener names a Secret, but no Certificate for it is listed by `kubectl get certificate -n shop`.

**Evidence to collect:** the annotations and TLS block (`kubectl describe ingress shop -n shop`, or `kubectl describe gateway public -n gateway-system`).

**Common causes:** neither `cert-manager.io/issuer` nor `cert-manager.io/cluster-issuer` is set; the Ingress has no `tls` entry with a `secretName`; the annotation is on an HTTPRoute, not on the Gateway; a listener fails a requirement in the table above; Gateway API support is not enabled, or the CRDs were installed after cert-manager started.

**Fix:** correct the manifest in Git. For the Gateway case, set `config.gatewayAPI.enabled` and restart the controller. **Prevention:** `/platform-kubernetes:cert-manager review` on the manifests before merge. **Rollback:** revert the commit.

### Problem 2: the issuer is not Ready, or the Certificate points at the wrong one

**Symptoms:** the CertificateRequest is not Ready and its message names the issuer; `kubectl get clusterissuer` shows `READY False`.

**Evidence to collect:** `kubectl describe certificaterequest <name> -n shop` (the `Issuer Ref` block) and `kubectl describe clusterissuer letsencrypt-prod`.

**Common causes:**
- `issuerRef.kind` omitted, so cert-manager looks for an `Issuer` in the namespace; or the name is misspelled.
- `Failed to update ACME account:400 urn:ietf:params:acme:error:invalidEmail`: the issuer's email is not valid.
- `Failed to register ACME account: secrets "..." already exists`: a leftover account key from an earlier issuer.

**Fix:** correct `issuerRef` or the issuer in Git. For the leftover account key, the documented fix is to remove that Secret so it is recreated (**mutating**; ask first, and confirm no other issuer uses it). **Rollback:** revert the manifest.

### Problem 3: an HTTP-01 challenge stays pending

**Symptoms:** `kubectl describe challenge` shows `Reason: Waiting for http-01 challenge propagation: failed to perform self check GET request 'http://shop.example.com/.well-known/acme-challenge/...'`.

**Evidence to collect:** the status code or error in that reason; whether the URL answers from the internet and from inside the cluster (`/platform-kubernetes:linux` for the DNS and connectivity checks); that the solver Pod is running; `kubectl describe ingress -n shop` for the solver Ingress.

**Common causes:**
- 404: the solver Ingress has a class no controller serves, or the solver Pod is not running.
- Connection error from inside the cluster only: NAT loopback, split-horizon DNS, or separate public and private ingress.
- `tls: handshake failure` in the self-check: the ingress controller has no certificate to serve yet.
- DNS for the hostname points somewhere else, or port 80 is closed.

**Fix:** correct `ingressClassName` or the Gateway `parentRefs`; open port 80; for the inside-only failure set `waitInsteadOfSelfCheck`; for the handshake failure set `cert-manager.io/issue-temporary-certificate: "true"` on the Ingress, and `acme.cert-manager.io/http01-edit-in-place: "true"` where the controller cannot serve two Ingresses for one host. Then delete the stuck Order (**mutating**, ask first) so a new one is created. **Rollback:** revert the manifest; a deleted Order is recreated by cert-manager.

### Problem 4: a DNS-01 challenge stays pending or reports a provider error

**Symptoms:** `Waiting for dns-01 challenge propagation` that never clears, or an access error from the DNS provider in the Challenge events. On Azure without ambient credentials: `ClientID was omitted without providing one of --cluster-issuer-ambient-credentials or --issuer-ambient-credentials`.

**Evidence to collect:** the Challenge events; whether the `_acme-challenge` TXT record exists at the provider and resolves publicly (`/platform-kubernetes:linux`); which identity the controller Pod carries (`kubectl describe pod -n cert-manager -l app.kubernetes.io/component=controller`, read-only).

**Common causes:** the identity lacks the zone permission or is not attached to the controller; the solver sits on an `Issuer`, where ambient credentials are off; cert-manager picked the wrong zone because a resolver filters SOA records; the cluster's resolver sees an internal view without the public TXT record.

**Fix:** grant the permission with the owning cloud command (`/platform-cloud-ops:aws`, `/platform-cloud-ops:azure`, `/platform-cloud-ops:gcp`); move the solver to a ClusterIssuer; set `--dns01-recursive-nameservers` and `--dns01-recursive-nameservers-only` for the resolver cases. **Prevention:** issue one staging Certificate after every identity change. **Rollback:** revert the controller flags or the binding.

### Problem 5: the ACME server rate limits the request

**Symptoms:** the Order or CertificateRequest fails with a rate limit message; the Certificate has `Issuing False` and `status.lastFailureTime` set.

**Evidence to collect:** the message (it names the limit), and how many Certificates share the registered domain or the same set of names.

**Common causes:** repeated failed validations (5 per name per hour); the same names requested again and again by recreated namespaces or preview environments (5 every 7 days per exact set); many hostnames under one registered domain (50 every 7 days).

**Fix:** wait for the limit to refill; the response's `Retry-After` header says how long. Fix the underlying failure on the staging issuer first. Do not loop `cmctl renew`: every attempt spends the limit again. **Prevention:** staging issuers outside production, and Secrets that survive environment recreation. **Rollback:** nothing to undo.

### Problem 6: the Certificate is Ready but the site shows another or an expired certificate

**Symptoms:** browser warning for an expired or mismatched certificate while `kubectl get certificate` shows `READY True`.

**Evidence to collect:** the served certificate (the `openssl` command above) compared with `cmctl status certificate shop-example-com -n shop`; the Secret name and namespace the Ingress `tls` entry or Gateway `certificateRefs` points at.

**Common causes:** the Ingress or listener names a different Secret; the Secret is in another namespace than the Ingress or Gateway; some controllers serve a default certificate when the referenced Secret is missing; a Secret made or copied by hand that no Certificate manages, so its names and dates are never corrected (cert-manager reissues a managed Secret whose names do not match its Certificate); a proxy or CDN in front that holds its own certificate; a consumer that did not reload after renewal.

**Fix:** point the Ingress or listener at the Certificate's `secretName` in its own namespace, or create the Certificate where TLS terminates. Listener and route faults go to `/platform-kubernetes:gateway-api`. **Prevention:** one Certificate per place of termination, never a copied Secret. **Rollback:** revert the manifest.

## Not covered in this draft

- CA, Vault, Venafi, self-signed and external issuers; trust distribution; the CSI driver.
- ListenerSet support, External Account Bindings, alternative certificate chains and renewal windows (`spec.renewal`).
- Prometheus metrics and expiry alerts for certificates: use `/platform-cloud-ops:observability`.
- The dedicated ServiceAccount (`auth.kubernetes.serviceAccountRef`) and IRSA variants for Route 53, and cross-account access.
- Installing or upgrading cert-manager, and the webhook troubleshooting page.

## Sources

Fetched and checked on 2026-12-12.

- cert-manager, Troubleshooting: https://cert-manager.io/docs/troubleshooting/ and https://cert-manager.io/docs/troubleshooting/acme/
- cert-manager, ACME Orders and Challenges: https://cert-manager.io/docs/concepts/acme-orders-challenges/
- cert-manager, ACME issuer, HTTP01 and DNS01 (Route53, Google CloudDNS, AzureDNS): https://cert-manager.io/docs/configuration/acme/
- cert-manager, Certificate resource: https://cert-manager.io/docs/usage/certificate/
- cert-manager, Annotated Ingress resource and Annotated Gateway resource: https://cert-manager.io/docs/usage/ingress/ and https://cert-manager.io/docs/usage/gateway/
- cert-manager, cmctl: https://cert-manager.io/docs/reference/cmctl/
- cert-manager, API reference, FAQ and supported releases: https://cert-manager.io/docs/reference/api-docs/, https://cert-manager.io/docs/faq/ and https://cert-manager.io/docs/releases/
- Let's Encrypt, Rate Limits, Challenge Types and Staging Environment: https://letsencrypt.org/docs/rate-limits/, https://letsencrypt.org/docs/challenge-types/ and https://letsencrypt.org/docs/staging-environment/
- Kubernetes, kubectl get: https://kubernetes.io/docs/reference/kubectl/generated/kubectl_get/
- OpenSSL, s_client and x509: https://docs.openssl.org/master/man1/openssl-s_client/ and https://docs.openssl.org/master/man1/openssl-x509/
