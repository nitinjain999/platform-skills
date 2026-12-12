# Incident timeline: 2026-11-18-checkout-api-5xx

<!--
Copy this file to docs/incidents/<date>-<service>-<symptom>/timeline.md in the
repository that owns the service, then replace the sample values below.

- All times are UTC, read from the clock. A time taken from a log, an alert or a
  person names that source in the last column.
- Append lines. Correct a mistake with a new line; do not rewrite an earlier one.
- A cause is a `hypothesis` line until an evidence line supports it.
- No secrets and no customer data: write [REDACTED] or a count.
- Types: observe, hypothesis, decision, action, result, update.
-->

| Field | Value |
|---|---|
| Severity | SEV-2 |
| Status | Resolved |
| Service and environment | checkout-api, production, eu-west-1 |
| User impact | Card payments failing for about 18% of checkout requests in eu-west-1 |
| Incident commander | Payments on-call engineer |
| Communications | Held by the incident commander |
| Scribe | Held by the incident commander; lines drafted with `/platform-skills:incident-response` |
| Coordination | Incident channel and call in the team's chat tool |
| Started (impact began) | 2026-11-18T14:28Z |
| Detected | 2026-11-18T14:31Z |
| Declared | 2026-11-18T14:34Z |
| Mitigated (user impact ended) | 2026-11-18T14:49Z |
| Resolved (closed) | 2026-11-18T15:22Z |
| Caused by a change | Yes: checkout-api v2.31.0, deployed 14:24Z. Evidence: lines 14:36Z and 14:37Z |
| Temporary changes still in place | None |

## Timeline

| Time (UTC) | Type | Entry | Evidence or source |
|---|---|---|---|
| 14:24Z | observe | checkout-api v2.31.0 finished deploying to eu-west-1 | Deploy pipeline run for the release commit; time taken from the pipeline log |
| 14:28Z | observe | 5xx ratio on checkout-api in eu-west-1 began rising from its 0.2% baseline | Dashboard "checkout-api RED", panel "5xx ratio by region"; time read from the graph at 14:36Z |
| 14:31Z | observe | Alert CheckoutErrorRateHigh paged the payments on-call | Alert history |
| 14:34Z | decision | Incident declared, SEV-2: a core journey is failing for a measurable share of users. Commander, communications and scribe: one person | — |
| 14:36Z | observe | 5xx at 18.4% in eu-west-1. eu-central-1, still on v2.30.4, at 0.2% | Same panel |
| 14:37Z | observe | Logs from the v2.31.0 pods saved before any rollback: payment-provider client requests time out at 500 ms | Log query saved as "checkout-api provider timeouts 2026-11-18" |
| 14:38Z | hypothesis | The payment-provider client upgrade in v2.31.0 is the cause. Not confirmed: supported by timing, the unaffected region and the timeout logs | Lines 14:24Z, 14:36Z, 14:37Z |
| 14:40Z | update | Update 1 sent (Investigating). Next due 15:10Z | Incident channel |
| 14:41Z | decision | Proposal approved by the incident commander: roll back to v2.30.4 by reverting the release commit in Git | Proposal block in the session |
| 14:42Z | action | Revert of the release commit merged by the payments on-call engineer; the reconciler is applying it | Revert commit in the deployment repository |
| 14:44Z | update | Update 2 sent (Mitigating). Next due 15:10Z | Incident channel |
| 14:47Z | result | Rollout complete: every checkout-api pod in eu-west-1 runs v2.30.4 | Rollout status |
| 14:49Z | result | 5xx ratio at 0.3%, under the 1% target named in the proposal. User impact ended | Same panel |
| 15:05Z | update | Update 3 sent (Monitoring). Next due 15:35Z | Incident channel |
| 15:20Z | result | 5xx ratio at 0.2% for 30 minutes. Alert cleared at 14:53Z. No temporary changes in place | Same panel; alert history |
| 15:21Z | update | Final update sent (Resolved). Postmortem draft due 2026-11-25 | Incident channel |
| 15:22Z | decision | Incident closed by the incident commander | — |
