# FinOps Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user to run in their own terminal.

Covers all `/platform-cloud-ops:finops` mode logic: cost estimates on pull requests with Infracost, in-cluster cost allocation with OpenCost, and a tag-enforcement pattern that holds across Terraform, CI, the AWS account and Kubernetes.

**Verified against:** Infracost CLI 0.10.x and `infracost/actions/diff` v4.2.0, OpenCost chart 2.5.33 (OpenCost 1.121.3), AWS Config managed rule `REQUIRED_TAGS`, Kyverno `policies.kyverno.io/v1`. Working example: `https://github.com/nitinjain999/platform-skills/tree/v2.0.1/examples/finops`.

## Ownership boundary

| Question | Authoritative skill |
|---|---|
| What will this change cost, where is spend going, why are resources untagged | **`/platform-cloud-ops:finops`** |
| Cost as one dimension of a PR review | `/platform-security:pr-review` (cost mode points here for the tooling) |
| Writing or testing the Rego policy itself | `/platform-security:opa` |
| Writing or testing the Kyverno policy itself | `/platform-security:kyverno` |
| Right-sizing nodes and Spot strategy | `/platform-kubernetes:karpenter` |
| Capacity planning | `/platform-devex:product` |

## Tag enforcement in four layers

One layer is never enough: each misses a path the next one catches.

| Layer | Mechanism | Misses |
|---|---|---|
| 1. Terraform provider | `default_tags` from a validated `required_tags` variable | Resources outside Terraform; resources whose own `tags` override a default with an empty value |
| 2. CI | Conftest on `terraform show -json` output, checking `tags_all` (or `tags`) of every created or updated `aws_*` resource | Anything not deployed through that pipeline |
| 3. AWS account | AWS Config `REQUIRED_TAGS` (up to six keys, `tag1Key`…`tag6Key`) | Resource types the rule does not support, and any type the Config recorder is not recording; it also detects after the fact, so pair it with remediation or a report. Cover the gap with the Resource Groups Tagging API or Cost Explorer's untagged-spend view |
| 4. Kubernetes | Kyverno `ValidatingPolicy` on namespaces (and workloads if you allocate by workload) | Cloud resources |

Keep the key list identical in all four. Start the Kyverno policy in `Audit`; promote to `Deny` once PolicyReports show zero violations (`/platform-security:kyverno`).

AWS Organizations tag policies and service control policies can enforce tags at creation time across accounts; they are the next step when Config detection is not enough, and they belong to the account-level governance owner.

## Cost on pull requests (Infracost)

`infracost/actions/diff` checks out base and head, estimates both, and posts one PR comment it keeps updated. It needs an `INFRACOST_API_KEY` secret. Pin the action to its commit SHA, give the job only `contents: read` and `pull-requests: write`, and check out with `persist-credentials: false`; `https://github.com/nitinjain999/platform-skills/blob/v2.0.1/examples/finops/workflows/infracost.yml` does all three.

Locally, to see the cost change before you push:

```bash
infracost auth login   # once: browser sign-in; the CLI stores its own API key
infracost breakdown --path=. --format=json --out-file=/tmp/infracost-base.json   # on the base branch
infracost diff --path=. --compare-to=/tmp/infracost-base.json                     # on your branch
```

Leave the PR comment to CI. The action posts it with the job's own `github.token`, so no token passes through a shell. In another CI system, `infracost comment github` takes the token through its `--github-token` flag; fill it from that system's secret store.

Read the estimate as a direction, not an invoice: usage-based costs (data transfer, requests, Lambda invocations) depend on usage you have not described.

## In-cluster allocation (OpenCost)

OpenCost reads usage from Prometheus and prices it, then allocates cost by namespace, label, controller and pod. It needs a Prometheus that scrapes the cluster (`opencost.prometheus.internal` for an in-cluster service, `external.url` otherwise). Set `opencost.exporter.defaultClusterId` per cluster so multi-cluster data stays separable. Allocation by label only works if the labels exist, which is what layer 4 enforces.

## Rollback

| Change | Rollback |
|---|---|
| A tag rule blocks a legitimate change | Fix the tags in the change; if the rule itself is wrong, revert it in Git. Never bypass the gate for one PR |
| Kyverno promoted to `Deny` too early | Set `validationActions` back to `[Audit]` |
| OpenCost misbehaves | Revert or suspend its HelmRelease; it is read-only and affects no workload |
| Infracost comment noise | Narrow the workflow `paths`; the action never blocks a merge on its own |
