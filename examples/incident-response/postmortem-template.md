# Postmortem: checkout-api payment failures in eu-west-1, 2026-11-18

<!--
Copy this file next to the incident's timeline.md as postmortem.md, then replace
the sample values below.

- Blameless: describe what in the system made the failure possible. Roles, not names.
- Every factual statement points at its evidence: a timeline line, a saved query, a diff.
- Contributing factors, plural. "Human error" is where the inquiry starts, not where it ends.
- No secrets and no customer data: write [REDACTED] or a count.
- All times are UTC.
-->

| Field | Value |
|---|---|
| Status | Draft, in review |
| Incident | 2026-11-18-checkout-api-5xx, SEV-2 |
| Author | Payments on-call engineer |
| Reviewers | Payments platform lead; one engineer from outside the team |
| Timeline file | `timeline.md` |

## Summary

On 2026-11-18, card payments failed for about 15% of checkout requests in eu-west-1 for 21 minutes (14:28Z to 14:49Z). A release of checkout-api upgraded the payment-provider client library, and the new version's default timeout is shorter than the provider's response time in production. The on-call engineer rolled the release back by reverting it in Git, and the error rate returned to normal. No payment was charged twice and no data was lost.

## Impact

| Measure | Value | Source |
|---|---|---|
| Duration of user impact | 21 minutes, 14:28Z to 14:49Z | Timeline header |
| Failed requests | 6,180 of 41,200 checkout requests (15.0%); peak 18.4% at 14:36Z | Saved query "checkout 5xx by region", 14:28Z to 14:49Z |
| Users affected | About 4,900 customers saw at least one failed payment (estimate) | Distinct sessions with a 5xx in the window; an estimate, because a retry shares its session |
| Regions | eu-west-1 only. eu-central-1 was not affected | Same query |
| Data loss | None. Failed payments were not charged | Payment-provider reconciliation report for 2026-11-18 |
| Error budget | About 9% of the 30-day budget for checkout in eu-west-1 (99.9% target) | SLO dashboard |
| Time to detect | 3 minutes, 14:28Z to 14:31Z | Timeline header |
| Time to restore | 21 minutes from start, 18 minutes from detection | Timeline header |

## Timeline

All times UTC. The full record is in `timeline.md`.

| Time | Event |
|---|---|
| 14:24Z | checkout-api v2.31.0 finished deploying to eu-west-1 |
| 14:28Z | 5xx ratio began rising from 0.2% |
| 14:31Z | Alert CheckoutErrorRateHigh paged the on-call engineer |
| 14:34Z | Incident declared, SEV-2 |
| 14:37Z | Logs saved from the failing pods: provider requests time out at 500 ms |
| 14:41Z | Rollback to v2.30.4 approved |
| 14:42Z | Revert commit merged |
| 14:47Z | Rollout complete |
| 14:49Z | 5xx ratio at 0.3%. User impact ended |
| 15:22Z | Incident closed after 30 minutes at baseline |

## Contributing factors

1. **The new client library version changed a default.** v2.31.0 upgraded the payment-provider client by one major version. The new version lowers the default request timeout from 5 s to 500 ms, and checkout-api did not set the timeout itself. Evidence: the release diff; the library changelog; timeline line 14:37Z.
2. **Staging cannot show this failure.** The staging payment-provider sandbox answers in 80 ms at p99. Production in eu-west-1 answers in 620 ms at p99. A 500 ms timeout passed every pre-production test. Evidence: provider latency panels for staging and production, 2026-11-18.
3. **The rollout replaced every pod in the region in one step.** Nothing compared the new version's error rate with the old one's before all traffic moved. Evidence: pipeline definition; the rollout that finished at 14:24Z.
4. **The dependency update did not surface the behaviour change.** The update arrived as a routine version bump, and its description carried the version number, not the changelog entry about the timeout. Review had no prompt to look for it. Evidence: the release pull request.

## What went well

- Releasing one region at a time kept eu-central-1 on v2.30.4. That limited the impact and gave a clean comparison within two minutes of declaring.
- The alert paged three minutes after impact began.
- Logs were saved from the failing pods before the rollback replaced them.
- The rollback was a Git revert, so the reconciler applied it and nothing undid it afterwards.

## What went poorly

- From approval to a healthy service took eight minutes, five of them waiting for the full pipeline to run on the revert commit.
- The checkout-api runbook had no rollback section. The on-call engineer worked the procedure out during the incident.
- Nothing pointed at the provider client. The timeout was found by reading logs.

## Where we got lucky

- eu-central-1 was scheduled to receive the same release at 16:00Z. About ninety minutes later, both regions would have been failing.
- It happened in working hours with the on-call engineer already at a keyboard.

## Action items

| Action | Type | Owner | Due | Tracking |
|---|---|---|---|---|
| Set the payment-provider client timeout explicitly in checkout-api configuration, so a library default cannot change it | prevent | Checkout team | 2026-11-27 | PAY-1844 |
| Add a canary step to the checkout-api rollout: stop the release if the new pods' 5xx ratio exceeds 1% at 10% of traffic | prevent | Payments platform team | 2026-12-09 | PAY-1842 |
| Add production-like latency (620 ms at p99) to the staging payment-provider sandbox | prevent | Payments platform team | 2026-12-16 | PAY-1843 |
| Alert when the payment-provider client timeout ratio exceeds 2% for 2 minutes, with a runbook link | detect | Checkout team | 2026-12-02 | PAY-1845 |
| Add a "Rollback" section to the checkout-api runbook: revert in Git, expected duration, how to verify | mitigate | Payments on-call lead | 2026-11-27 | PAY-1846 |
| Let a revert commit skip the long integration stage of the pipeline, with the same approval as any change | mitigate | Payments platform team | 2026-12-16 | PAY-1848 |
| Staging chaos experiment: 700 ms of latency on the payment-provider egress. It passes when the PAY-1845 alert fires within 3 minutes and the 5xx ratio is back under 1% within 2 minutes of the fault ending | detect | Payments platform team | 2026-12-18 | PAY-1847 |

Types: `prevent` stops this class of failure, `detect` shortens the time to notice it, `mitigate` makes the next one smaller or shorter.

## Delivery metrics record

| Field | Value |
|---|---|
| Caused by a change | Yes: checkout-api v2.31.0 |
| Counts as a failed deployment | Yes, one |
| Time to restore | 21 minutes, started to mitigated |
| Unplanned deployment made to recover | Yes, one: the revert |

## Review

| Reviewer | Date | Outcome |
|---|---|---|
| Payments platform lead | 2026-11-26 | Approved; PAY-1842 raised in priority |
| Engineer from the search team | 2026-11-26 | Approved; asked for the estimate method under "Users affected", now added |
