---
name: secrets
description: "Set up, debug, rotate and audit Kubernetes secrets with External Secrets or Sealed Secrets. Use when an ExternalSecret shows SecretSyncError, a SecretStore is NotReady, kubeseal says no key could decrypt secret, or a password needs rotating. Not for leaked secrets: use kingfisher for that."
argument-hint: "[design|eso|sealed|rotate|audit] [namespace or manifest path]"
title: "Secrets Command"
sidebar_label: "secrets"
custom_edit_url: null
---

# Secrets Command

Structured guidance for secrets strategy, External Secrets Operator, Sealed Secrets, rotation, and Kubernetes-side secrets audit.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Activation

```
/platform-skills:secrets design   # ESO vs Sealed Secrets decision; choose a strategy for the cluster
/platform-skills:secrets eso      # ExternalSecret/SecretStore scaffold; debug sync errors
/platform-skills:secrets sealed   # seal, rotate, backup master key; troubleshoot decryption failures
/platform-skills:secrets rotate   # rotation runbook — update provider value, force sync, verify pods reload
/platform-skills:secrets audit    # find bad SA tokens, unhealthy ExternalSecrets, missing secrets
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. design   — choose ESO vs Sealed Secrets for a cluster or workload
  2. eso      — scaffold ExternalSecret/SecretStore, or debug a sync error
  3. sealed   — seal a new secret, rotate an existing one, or back up the master key
  4. rotate   — end-to-end rotation runbook for a live secret
  5. audit    — find service account token secrets, unhealthy ExternalSecrets, plain secrets in Git

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected):
- **design**: `What is the backend — AWS Secrets Manager, Azure Key Vault, HashiCorp Vault, or no cloud provider?`
- **eso**: `Paste the ExternalSecret or SecretStore YAML, or describe the sync error.`
- **sealed**: `New secret or rotating an existing one? Which namespace?`
- **rotate**: `Which secret is rotating — database password, API key, TLS cert? Which backend?`
- **audit**: `Cluster name and namespace scope. Any specific concern — Git scan, SA tokens, ESO health?`

---

## Mode: design

**Triggers:** which pattern, ESO vs Sealed Secrets, choose secrets strategy, what should I use

Read `references/secrets.md` before responding.

### Decision matrix

| Pattern | Best for | Tradeoff |
|---|---|---|
| External Secrets Operator (ESO) | Cloud-native backends: AWS Secrets Manager, Azure Key Vault, GCP Secret Manager, HashiCorp Vault | Runtime dependency on provider; requires workload identity or static credentials |
| Sealed Secrets | Air-gapped or GitOps-first teams; no external runtime dependency | Rotation requires re-sealing and a Git commit; master key backup is critical |

**Pick ESO when:**
- Cluster has workload identity (IRSA on EKS, Azure Workload Identity on AKS, Vault Kubernetes auth)
- Rotation should propagate automatically without a Git commit
- Secrets are managed centrally in a provider (team already uses AWS SM / Azure KV / Vault)

**Pick Sealed Secrets when:**
- No cloud provider or Vault
- Air-gapped environment
- Team prefers all cluster state — including encrypted secrets — reviewable in Git without a runtime backend

**Handoffs:**
- For filesystem or Git history scanning for leaked secrets → `/platform-skills:trivy` (`--scanners secret`)
- For Azure Key Vault identity setup → `/platform-skills:azure identity`
- For AWS IRSA setup → `/platform-skills:aws`
- For GKE Workload Identity setup → `/platform-skills:gcp identity`

---

## Mode: eso

**Triggers:** ExternalSecret, SecretStore, ClusterSecretStore, sync error, ESO, external secrets operator, SecretSyncError

Read `references/secrets.md` → External Secrets Operator section before responding.

> **Before generating commands, confirm:**
> - ESO namespace — common values: `external-secrets`, `platform-system`, `kube-system`. Discover with: `kubectl get pods -A | grep external-secrets`
> - ESO deploy name — common values: `external-secrets`, `external-secrets-controller`. Discover with: `kubectl get deploy -n <eso-namespace>`
> - ESO service account name — the SA annotated with IRSA or Workload Identity. Common: `external-secrets-sa`, but teams name it differently.
>
> Substitute these into all namespace flags, `kubectl logs`, and `serviceAccountRef` fields below.

### ExternalSecret scaffold (provider-agnostic)

All ESO manifests here use `external-secrets.io/v1`, which needs ESO v0.16.0 or later. Current ESO releases (checked at chart 2.15.0) no longer serve `v1beta1`, so move older manifests to `v1`. The fields used below have the same names in both versions.

```yaml
apiVersion: external-secrets.io/v1
kind: ExternalSecret
metadata:
  name: database-credentials
  namespace: app-team
spec:
  refreshInterval: 1h
  secretStoreRef:
    name: my-secret-store
    kind: SecretStore
  target:
    name: database-credentials
    creationPolicy: Owner
  data:
    - secretKey: DB_PASSWORD
      remoteRef:
        key: prod/app-team/db
        property: password
```

### SecretStore — provider examples

**AWS Secrets Manager (IRSA):**

```yaml
apiVersion: external-secrets.io/v1
kind: SecretStore
metadata:
  name: my-secret-store
  namespace: app-team
spec:
  provider:
    aws:
      service: SecretsManager
      region: eu-north-1
      auth:
        jwt:
          serviceAccountRef:
            name: external-secrets-sa
```

Required IAM (least privilege):

```json
{
  "Effect": "Allow",
  "Action": "secretsmanager:GetSecretValue",
  "Resource": "arn:aws:secretsmanager:<region>:<account>:secret:prod/app-team/*"
}
```

**Azure Key Vault (Workload Identity):**

```yaml
apiVersion: external-secrets.io/v1
kind: SecretStore
metadata:
  name: my-secret-store
  namespace: app-team
spec:
  provider:
    azurekv:
      authType: WorkloadIdentity
      vaultUrl: "https://my-keyvault.vault.azure.net"
      serviceAccountRef:
        name: external-secrets-sa
```

The managed identity needs `Key Vault Secrets User` on the Key Vault.

**HashiCorp Vault (Kubernetes auth):**

```yaml
apiVersion: external-secrets.io/v1
kind: SecretStore
metadata:
  name: my-secret-store
  namespace: app-team
spec:
  provider:
    vault:
      server: "https://vault.example.com"
      path: "secret"
      version: "v2"
      auth:
        kubernetes:
          mountPath: "kubernetes"
          role: "app-team-role"
          serviceAccountRef:
            name: external-secrets-sa
```

### Debug ESO sync errors

```bash
# Sync status and last sync time
kubectl get externalsecret -n app-team database-credentials

# Full status including error message
kubectl describe externalsecret -n app-team database-credentials

# Operator logs for this secret
kubectl logs -n external-secrets deploy/external-secrets \
  | grep -i "database-credentials"

# SecretStore health
kubectl get secretstore -n app-team my-secret-store
kubectl describe secretstore -n app-team my-secret-store
```

| Symptom | Cause | Fix |
|---|---|---|
| `SecretSyncError: unauthorized` / `AccessDenied` | Identity missing the required permission | Check provider access policy; verify IRSA/Workload Identity annotation |
| `SecretSyncError: not found` | Secret path wrong or deleted in provider | Verify `remoteRef.key` matches the exact name in the backend |
| Secret exists but data is stale | `refreshInterval` too long | Reduce interval or force sync: `kubectl annotate externalsecret database-credentials force-sync=YOUR_TIMESTAMP --overwrite -n app-team` (any value that differs from the last one) |
| `SecretStore` shows `NotReady` | Provider unreachable or auth misconfigured | Check network connectivity to the provider; re-validate identity setup |
| Pod can't read the Secret | Pod references wrong Secret name or key | Verify `envFrom`/`secretKeyRef` in pod spec matches `target.name` and `secretKey` |

---

## Mode: sealed

**Triggers:** SealedSecret, kubeseal, seal, sealed secrets, no key could decrypt, master key, backup

Read `references/secrets.md` → Sealed Secrets section before responding.

### Interview — ask before generating any commands

Before writing any `kubeseal` or `kubectl` commands, collect the following. Different organisations deploy the controller with different names and namespaces.

```
Q1 — Controller namespace:
  Where is the sealed-secrets controller running?
  (common: sealed-secrets, kube-system, platform-system — check with: kubectl get pods -A | grep sealed)

Q2 — Controller Service name:
  What is the controller Service name? (used by kubeseal --controller-name — this is the Service, not the Deployment)
  (common: sealed-secrets, sealed-secrets-controller — check with: kubectl get svc -n <namespace> | grep sealed)

Q3 — Secret namespace:
  Which namespace will the unsealed Secret live in?

Q4 — Secret name:
  What is the name of the secret?

Q5 — Action:
  1. Seal a new secret
  2. Rotate an existing sealed secret
  3. Back up the master key
  4. Restore the master key
  5. Troubleshoot a decryption failure
```

Use the answers to substitute `<controller-namespace>`, `<controller-name>`, and `<secret-namespace>` in all commands below. Never output hardcoded namespace or deployment names — always use the values the user provided.

> **Note:** `<controller-name>` means the **Service name** when used with `kubeseal --controller-name`, and the **Deployment name** when used with `kubectl rollout restart deploy/<controller-name>`. If they differ in your cluster, substitute accordingly.

### Seal a new secret

```bash
# Fetch the cluster public key — run once per cluster or after key rotation
kubeseal --fetch-cert \
  --controller-name=<controller-name> \
  --controller-namespace=<controller-namespace> \
  > pub-cert.pem

# Create a plain Secret and immediately seal it — never commit the plain Secret
kubectl create secret generic <secret-name> \
  --namespace=<secret-namespace> \
  --from-literal=KEY=YOUR_SECRET_VALUE \
  --dry-run=client -o yaml \
  | kubeseal --cert pub-cert.pem --format yaml \
  > <secret-name>-sealed.yaml

git add <secret-name>-sealed.yaml
git commit -m "chore: seal <secret-name> for <secret-namespace>"
```

`YOUR_SECRET_VALUE` stands for the real credential, which the user takes from wherever it was issued (the database, the vendor console, their password manager). It exists in plain text only inside this pipe: only the sealed file is written and committed.

### Rotate an existing sealed secret

```bash
kubectl create secret generic <secret-name> \
  --namespace=<secret-namespace> \
  --from-literal=KEY=YOUR_NEW_SECRET_VALUE \
  --dry-run=client -o yaml \
  | kubeseal --cert pub-cert.pem --format yaml \
  > <secret-name>-sealed.yaml

git add <secret-name>-sealed.yaml
git commit -m "chore: rotate <secret-name>"
```

After GitOps applies the updated SealedSecret:
- Pods using a mounted volume pick up the new value automatically via kubelet refresh
- Pods using env vars require a rollout restart: `kubectl rollout restart deployment/<name> -n <secret-namespace>`

### Back up the master key

The controller's private keys are the Secrets labelled `sealedsecrets.bitnami.com/sealed-secrets-key` in `<controller-namespace>`. Without them, sealed secrets cannot be decrypted after cluster recreation. Back them up from the cluster straight to backup storage, so the private keys never land on a workstation. With Velero:

```bash
# A schedule, not a one-off: the controller adds a new sealing key every 30 days,
# and a backup taken before that cannot decrypt secrets sealed after it
velero schedule create sealed-secrets-keys \
  --schedule="0 3 * * *" \
  --include-namespaces <controller-namespace> \
  --include-resources secrets \
  --selector sealedsecrets.bitnami.com/sealed-secrets-key
```

Whoever can read this backup can decrypt every SealedSecret in Git: keep the backup bucket encrypted and readable only by the backup and break-glass roles. For installing Velero → `/platform-skills:backup-dr`. Without a cluster backup tool, use the manual export in the [Sealed Secrets backup FAQ](https://github.com/bitnami-labs/sealed-secrets#how-can-i-do-a-backup-of-my-sealedsecrets). That file holds the private keys, so it goes straight into a vault or an encrypted store, never into Git or a shared drive.

### Restore the master key

Restore the key Secrets before the controller starts, or restart the controller afterwards so it loads them:

```bash
velero backup get     # backups from the schedule are named sealed-secrets-keys-<timestamp>
velero restore create --from-backup <backup-name> \
  --selector sealedsecrets.bitnami.com/sealed-secrets-key
kubectl rollout restart deploy/<controller-name> -n <controller-namespace>
```

### Troubleshoot

```bash
# Confirm the controller is running
kubectl get pods -n <controller-namespace>

# Inspect SealedSecret status
kubectl describe sealedsecret <secret-name> -n <secret-namespace>

# Controller logs for decryption errors
kubectl logs -n <controller-namespace> deploy/<controller-name> | tail -50
```

| Symptom | Cause | Fix |
|---|---|---|
| `no key could decrypt secret` | Sealed with an old key after rotation | Re-seal with current cluster public key using `--fetch-cert` |
| Secret not created after GitOps sync | `metadata.namespace` mismatch | Ensure namespace in the sealed YAML matches where it will be applied |
| `cannot fetch key: secret not found` | Controller lost its own key Secret | Restore master key from backup before applying any sealed secrets |

---

## Mode: rotate

**Triggers:** rotate, rotation runbook, change password, new token, expired credential, update secret

Apply this runbook for any secret rotation. Steps 1, 2 and 4 change the provider, the cluster and running pods: show each command and run it only after the user confirms.

### Step 1 — Update the value in the provider

Prefer the provider's own rotation: it generates the new value and applies it to the backend, so nobody handles the credential.

**AWS Secrets Manager** (rotation already configured, managed or with a rotation function):
```bash
aws secretsmanager rotate-secret \
  --secret-id prod/app-team/db \
  --profile <aws-profile>

# Rotation is asynchronous; this returns metadata only, never the value
aws secretsmanager describe-secret \
  --secret-id prod/app-team/db \
  --query '{LastRotated:LastRotatedDate,Stages:VersionIdsToStages}' \
  --profile <aws-profile>
```

Without rotation configured, set the new value in the Secrets Manager console, or follow AWS's [guidance for keeping a secret out of shell history](https://docs.aws.amazon.com/secretsmanager/latest/userguide/security_cli-exposure-risks.html).

**Azure Key Vault:**
```bash
az keyvault secret set \
  --vault-name my-keyvault \
  --name db-password \
  --value "YOUR_NEW_DB_PASSWORD"
```

`YOUR_NEW_DB_PASSWORD` is the new credential from the backend that issued it. A value typed on the command line stays in shell history; setting it in the Azure portal avoids that.

**Sealed Secrets:** Re-seal with the new value (see `sealed` mode).

### Step 2 — Force sync (ESO)

```bash
# Note the Secret's current data hash first, to compare in Step 3.
# describe prints annotations, key names and sizes. The one exception is a
# kubernetes.io/service-account-token Secret, whose token it prints: never describe one.
kubectl describe secret database-credentials -n app-team | grep data-hash

# YOUR_TIMESTAMP: any value that differs from the last one, such as the current Unix time
kubectl annotate externalsecret database-credentials \
  force-sync=YOUR_TIMESTAMP --overwrite \
  -n app-team
```

### Step 3 — Verify the Kubernetes Secret was updated

Check sync status and metadata only. Never decode the Secret's data to compare values.

```bash
# Ready=True, reason SecretSynced, and a refreshTime after the force-sync
kubectl get externalsecret database-credentials -n app-team \
  -o jsonpath='{.status.conditions[?(@.type=="Ready")].status} {.status.conditions[?(@.type=="Ready")].reason} {.status.refreshTime}{"\n"}'

# ESO stamps every Secret it manages with a hash of its data: a hash that differs
# from the one noted in Step 2 means the new value landed
kubectl describe secret database-credentials -n app-team | grep data-hash

# Key names and sizes, without values
kubectl describe secret database-credentials -n app-team
```

### Step 4 — Reload pods if needed

```bash
# Pods using env vars require a restart to pick up the new Secret value
kubectl rollout restart deployment/<name> -n app-team
kubectl rollout status deployment/<name> -n app-team
```

Pods using mounted volumes reload automatically within the kubelet sync period (default 60s) — no restart needed unless the app reads the value at startup only.

### Step 5 — Validate the application is using the new credential

Test it functionally from inside the application's pod: its health endpoint, or the backend's own readiness check. Never print the value.

[//]: # (full-plugin-only)

```bash
# Application-specific validation — confirm connectivity to the backend
# Do NOT print secret values; test the connection functionally instead
kubectl exec -n app-team deploy/<name> -- \
  sh -c 'wget -qO- http://localhost:8080/healthz || curl -sf http://localhost:8080/healthz'
# For a database: test the connection, not the credential value
kubectl exec -n app-team deploy/<name> -- \
  pg_isready -h YOUR_DB_HOST -p 5432 2>/dev/null || echo "adjust command for your backend"
```

[//]: # (/full-plugin-only)

---

## Mode: audit

**Triggers:** audit, find plain secrets, SA token, kubernetes.io/service-account-token, secrets health, hygiene

This mode covers Kubernetes-side audit only. For filesystem and Git history scanning for leaked secrets → `/platform-skills:trivy` (fast, offline pattern check) or `/platform-skills:kingfisher` (adds live validation against the provider, blast-radius mapping, and revocation — reach for this when the question is "is it still live" rather than "does it match a pattern").

### Find workloads using legacy SA token secrets

List the Secrets of type `kubernetes.io/service-account-token` in every namespace, with each one's namespace, name and service account (the `kubernetes.io/service-account.name` annotation). Never print their data.

[//]: # (full-plugin-only)

```bash
# Find all kubernetes.io/service-account-token type secrets
kubectl get secrets -A \
  --field-selector type=kubernetes.io/service-account-token \
  -o custom-columns='NS:.metadata.namespace,NAME:.metadata.name,SA:.metadata.annotations.kubernetes\.io/service-account\.name'
```

[//]: # (/full-plugin-only)

Legacy manually-created SA token secrets do not auto-rotate. Migrate workloads to projected tokens (automatic since Kubernetes 1.24).

### Check ExternalSecret sync health across namespaces

```bash
# All ExternalSecrets and their status
kubectl get externalsecrets -A \
  -o custom-columns='NS:.metadata.namespace,NAME:.metadata.name,STATUS:.status.conditions[0].reason,LAST:.status.refreshTime'

# Find any not in Ready state
kubectl get externalsecrets -A \
  -o json \
  | jq -r '.items[] | select(.status.conditions[]?.type=="Ready" and .status.conditions[]?.status!="True") | "\(.metadata.namespace)/\(.metadata.name): \(.status.conditions[]?.message)"'
```

### Check for plain secrets committed to Git

```bash
# Trivy handles a fast, offline first pass — hand off explicitly
# trivy repo --scanners secret <repo-url>
# or for a local clone:
# trivy fs --scanners secret .

# Kingfisher adds live validation, blast-radius mapping, and revocation
# kingfisher scan <repo-url-or-path>
```

For a Git history and filesystem scan → `/platform-skills:trivy`. For live validation of what's found, or revocation of a confirmed-live credential → `/platform-skills:kingfisher`

### Check SecretStore health

```bash
kubectl get secretstores -A
kubectl get clustersecretstores

# Describe any not-ready stores
kubectl get secretstores -A -o json \
  | jq -r '.items[] | select(.status.conditions[]?.status!="True") | "\(.metadata.namespace)/\(.metadata.name): \(.status.conditions[]?.message)"'
```

### Operational rules to validate

- [ ] No plain `Secret` manifests committed to Git — verify the current tree with `git grep -l -E '^kind: Secret$' -- '*.yaml' '*.yml'` and the history with `git log --all --oneline -G'^kind: Secret$' -- '*.yaml' '*.yml'`
- [ ] All workloads use dedicated service accounts, not `default`
- [ ] No `kubernetes.io/service-account-token` type secrets for application API auth
- [ ] `ClusterSecretStore` used only for platform-wide secrets; namespace-scoped `SecretStore` for everything else
- [ ] Provider permissions scoped to minimum required paths — not `Resource: "*"` or all secrets in the vault

---

## Corner cases

Sources: External Secrets Operator v2.15.0 lifecycle guide, Sealed Secrets v0.41.2 README, Kubernetes Secrets documentation.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| The value changed in the provider but the Secret never updates | `spec.refreshInterval: 0` behaves like `refreshPolicy: CreatedOnce`: ESO syncs once and never again | `kubectl get externalsecret <name> -n <namespace> -o jsonpath='{.spec.refreshInterval} {.spec.refreshPolicy}'` | Set a non-zero `refreshInterval` |
| The Secret disappears when its ExternalSecret is deleted, renamed or pruned by GitOps | `creationPolicy: Owner` is the default: the Secret carries an `ownerReference` and is garbage collected with its ExternalSecret | `kubectl get externalsecret <name> -n <namespace> -o jsonpath='{.spec.target.creationPolicy}'`: empty means the default, `Owner` | Use `creationPolicy: Orphan` where the Secret must outlive the ExternalSecret |
| A SealedSecret stops decrypting after it was renamed or moved to another namespace | The default scope is `strict`: name and namespace are part of the encrypted data | Compare `metadata.name` and `metadata.namespace` with the values used at sealing time | Re-seal for the new name or namespace, or seal with `kubeseal --scope namespace-wide` or `--scope cluster-wide` |
| A SealedSecret is applied, but a Secret of that name already exists and keeps its old content | The controller manages an existing Secret only when the Secret is annotated `sealedsecrets.bitnami.com/managed: "true"`. It then overwrites the Secret and takes ownership of it | `kubectl describe secret <name> -n <namespace>` lists its annotations (and key sizes, never values) | Propose the annotation and let the user add it. `sealedsecrets.bitnami.com/patch: "true"` (v0.23.0 and later) keeps keys the SealedSecret does not carry |
| A sealing key or a SealedSecret file leaked, and the team waits for the 30-day key renewal | Renewal adds a key and keeps the old ones, so old SealedSecret files stay decryptable. `kubeseal --re-encrypt` does not update the object in the cluster and cannot protect copies already taken | List the sealing keys, without their key material: `kubectl describe secret -n <controller-namespace> -l sealedsecrets.bitnami.com/sealed-secrets-key` | Rotate the real values at their source, and renew the sealing key early (README: Early key renewal) |
| After a rotation a pod still reads the old value from a mounted file | A container that mounts the Secret through `subPath` receives no updates. A Secret with `immutable: true` cannot be changed at all, only deleted and recreated | Immutability: `immutable: true` in its manifest in Git or, when ESO manages it, `kubectl get externalsecret <name> -n <namespace> -o jsonpath='{.spec.target.immutable}'`. Mounts: `kubectl get deploy <name> -n <namespace> -o jsonpath='{.spec.template.spec.containers[*].volumeMounts[*].subPath}'` | Restart the workload after rotation. For an immutable Secret, recreate it and the pods that mount it |

---

## Common mistakes

- **Committing plain `Secret` manifests to Git** — use ESO, Sealed Secrets, or Vault. Rotate any secret that was ever in Git history.
- **`secretsmanager:GetSecretValue` with `Resource: "*"`** — scope to the specific path or secret name. Wildcard grants access to all secrets in the account.
- **Using `default` service account for ESO** — creates implicit access. Create a dedicated `external-secrets-sa` per namespace.
- **Sealed Secrets rotation without `--fetch-cert`** — if the controller key rotated since the last seal, the new SealedSecret cannot be decrypted. Always fetch the current cert before sealing.
- **Skipping the master key backup before cluster destruction** — without the backup, all sealed secrets in Git are permanently unreadable on the new cluster.
- **Relying on env var pod restart for mounted volume secrets** — mounted volume secrets refresh automatically; env vars do not. Know which pattern each workload uses before planning rotation.

---

## Reference

Full guidance: `references/secrets.md`

For filesystem and Git history secret scanning: `/platform-skills:trivy`

For Azure Key Vault identity setup: `/platform-skills:azure identity`

For AWS IRSA setup: `/platform-skills:aws`
