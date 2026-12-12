# Incident Response

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user to run in their own terminal.

Preview in 2.0.0: a first draft, not yet exercised in a live incident. Report problems as issues.

How to run a production incident from the first alert to a reviewed postmortem: declare, set a severity, name roles, keep a timeline, mitigate before diagnosing, keep stakeholders informed, close on evidence, and learn from it without blame. This guide backs the `/platform-cloud-ops:incident-response` command.

It is tool-neutral. Paging, the incident channel, the status page and the issue tracker are the team's own tools; this guide says what to do with them, not which buttons to press. The technical diagnosis and the fix belong to other commands: `/platform-kubernetes:debug`, `/platform-kubernetes:kubernetes`, `/platform-gitops:fluxcd` and `/platform-cloud-ops:observability` (see [observability.md](observability.md)).

The worked example throughout is one incident: card payments failing on `checkout-api` in eu-west-1 on 2026-11-18, after a release.

## When to declare

**Problem:** a team debugs quietly for forty minutes, each person changing something, and only then tells anyone. Nobody holds the overall state, and the first stakeholder update is an apology.

Declare early. Google's SRE book states it plainly: it is better to declare an incident early, find a simple fix and close it, than to spin up the process hours into a growing problem. The guideline its author's team follows: an event is an incident if any one of these is true:

- A second team is needed to fix the problem.
- The outage is visible to customers.
- The issue is unsolved after an hour of concentrated analysis.

---

## Severity

Severity is set by what users experience, not by what broke. It decides who is told, how often updates go out, and whether a postmortem is required.

| Is this true? Take the first row that is | Severity | Response | Update at least every |
|---|---|---|---|
| A core user journey is down for most users, or data is being lost or exposed | SEV-1 | All three roles filled, by different people if at all possible. Leadership told at once | 30 minutes |
| A core journey fails or is badly degraded for a measurable share of users | SEV-2 | Incident commander named. Communications and scribe filled, or explicitly held by the commander | 30 minutes |
| Impact is partial or has a workaround, or redundancy is gone with no user impact yet | SEV-3 | The owning team's on-call runs it and escalates if it grows | 60 minutes |
| No user impact, but someone must act | SEV-4 | A ticket. Not an incident | n/a |

Rules for using it:

- **When unsure between two levels, take the higher one.** PagerDuty's guide gives the same instruction.
- **A team's own matrix replaces this table.** The levels and intervals here are this handbook's defaults, chosen to agree with the 30-minute limit on silence that the `/platform-devex:product` command applies to incident updates. They are not a standard.
- **Suspected compromise or data exposure** also starts the team's security incident process, which has its own rules on who is told and what is written down. `/platform-security:runtime-security` covers the detection side.

---

## Roles

Three roles, named in the timeline header at declaration, even when one person holds all three.

| Role | Holds | Does not do |
|---|---|---|
| Incident commander | The overall state and the decisions: severity, which mitigation to try, when to close | Hands-on fixing, once a second person is available |
| Communications | Stakeholder updates, on the cadence, in the fixed shape | Diagnosis |
| Scribe | The timeline file: every decision, action and result, with a UTC time | Deciding |

The people doing the hands-on work are responders. The commander names them, and only they change the system.

How the three roles map to the two published models this guide draws on:

| This guide | Google SRE book, "Managing Incidents" | PagerDuty Incident Response guide |
|---|---|---|
| Incident commander | Incident Command: holds the high-level state, structures the response, and holds every position not delegated | Incident Commander |
| Communications | Communication: the public face of the response, issuing periodic updates to the team and stakeholders | Customer Liaison and Internal Liaison |
| Scribe | The living incident document, which the book calls the commander's most important responsibility | Scribe: documents the timeline as the incident progresses |
| Responders | Operational Work: the only group modifying the system during an incident | Subject Matter Experts |
| Not a role here: the header field "Temporary changes still in place" | Planning: longer-term issues, including tracking how the system has diverged from normal so it can be reverted | Deputy |

**One person, three roles.** Common at 03:00. Both models allow for it: in Google's, the commander holds whatever is not delegated; PagerDuty's says the roles are not meant to be filled by a different person in every incident. Say it in the timeline ("commander, communications and scribe: one person"), let the command draft the timeline lines and the updates, and hand a role over as soon as someone joins.

**Handoff.** A change of commander is explicit and acknowledged: the outgoing commander says who now holds the role, the incoming one confirms, and the scribe records it. The outgoing commander stays until that confirmation.

---

## The timeline file

**Problem:** the day after, nobody agrees on when the rollback started or why failover was rejected. The postmortem is written from chat scrollback and memory.

**Fix:** one Markdown file per incident, in the repository that owns the service, at a path the team chooses. The command suggests `docs/incidents/<date>-<service>-<symptom>/timeline.md`. It is appended to during the incident and becomes the source for every update and for the postmortem.

Rules:

- **UTC, from the clock.** A time read from a log, an alert or a person names that source.
- **One line per decision, action and result.** Three lines for one mitigation is normal: who approved it, what was run and by whom, what the signal did.
- **Append only.** A mistake is corrected with a new line.
- **Cause is a hypothesis until evidence sits beside it.** That is what the `hypothesis` line type is for.
- **No secrets, no customer data.** Write `[REDACTED]` or a count. If a credential leaked, record that it did and that it is being rotated.
- **Mind who can read it.** In a public or widely readable repository, keep incident files somewhere private and link to them.

Line types: `observe`, `hypothesis`, `decision`, `action`, `result`, `update`.

### Timeline template

```markdown
# Incident timeline: 2026-11-18-checkout-api-5xx

| Field | Value |
|---|---|
| Severity | SEV-2 |
| Status | Investigating |
| Service and environment | checkout-api, production, eu-west-1 |
| User impact | Card payments failing for about 18% of checkout requests in eu-west-1 |
| Incident commander | Payments on-call engineer |
| Communications | Held by the incident commander |
| Scribe | Held by the incident commander |
| Coordination | Incident channel and call in the team's chat tool |
| Started (impact began) | 2026-11-18T14:28Z |
| Detected | 2026-11-18T14:31Z |
| Declared | 2026-11-18T14:34Z |
| Mitigated (user impact ended) | |
| Resolved (closed) | |
| Caused by a change | Unknown |
| Temporary changes still in place | None |

## Timeline

| Time (UTC) | Type | Entry | Evidence or source |
|---|---|---|---|
| 14:34Z | decision | Incident declared, SEV-2. Commander, communications and scribe: one person | — |
| 14:36Z | observe | 5xx at 18.4% in eu-west-1 (baseline 0.2%). eu-central-1, still on v2.30.4, at 0.2% | Dashboard "checkout-api RED", panel "5xx ratio by region" |
| 14:38Z | hypothesis | The client upgrade in v2.31.0 is the cause. Not confirmed | Line 14:36Z |
| 14:41Z | decision | Rollback to v2.30.4 by Git revert approved by the incident commander | Proposal block |
| 14:42Z | action | Revert commit merged by the on-call engineer | Revert commit |
| 14:49Z | result | 5xx ratio at 0.3%. User impact ended | Same panel |
```

The complete worked file is `https://github.com/nitinjain999/platform-skills/blob/v2.0.1/examples/incident-response/timeline-template.md`.

---

## Mitigation before root cause

**Problem:** users are failing while the team reads code to understand why. Understanding can wait; users cannot.

The order, from Google's SRE book: stop the bleeding, restore service, and preserve the evidence for root-causing. Preserving evidence comes first in time, because it takes a minute and a mitigation can destroy it. Kubernetes events expire after about an hour by default, and a rollback replaces the pods whose logs explain the failure. `/platform-kubernetes:debug timeline 30` collects the last 30 minutes.

Choose the mitigation the evidence supports.

### Roll back

- **Evidence that justifies it:** errors began within minutes of a deploy or a config change; the previous version was healthy; the change carries no forward-only data migration.
- **Blast radius:** every user of the service gets the previous version. Fixes and features shipped since then disappear. If the change included a schema or data migration, the old code may not run against the new data: check before proposing.
- **Verify:** the user-facing error rate and latency return to the pre-change baseline, and the rollout is complete.
- **Undo:** roll forward by re-applying the change once it is fixed.

### Fail over

- **Evidence that justifies it:** one zone, region, node pool or replica is unhealthy while another is healthy, and the standby has been exercised recently enough to trust.
- **Blast radius:** all traffic lands on the standby. Its capacity, its cold caches, and any writes not yet replicated are the risks. A failover to an untested standby can turn a partial outage into a full one.
- **Verify:** the standby serves at the baseline error rate, and the direction of replication is known.
- **Undo:** fail back in a planned window. Failing back is a second change with its own proposal, never a reflex.

### Scale

- **Evidence that justifies it:** saturation with normal or higher traffic: CPU throttling, memory pressure, queue depth or connection pools at their limit. The errors are timeouts and 503s, not logic errors.
- **Blast radius:** more replicas open more connections to the database and to downstream services, and can move the failure there. Node capacity and cost.
- **Verify:** saturation falls, latency recovers, and nothing downstream starts failing.
- **Undo:** return to the replica count recorded in the timeline before the change. If an autoscaler owns the count, change its bounds instead and record the old ones.

### Feature flag off

- **Evidence that justifies it:** errors are confined to one feature or code path that has a flag, and the flag or the feature's dependency changed recently.
- **Blast radius:** users lose that feature, and so does anything that depends on it.
- **Verify:** errors on that path stop, and the rest of the journey is unaffected.
- **Undo:** turn the flag back on, gradually, after the fix.

### Shed load

- **Evidence that justifies it:** demand exceeds what the system can serve even after scaling, or retries are amplifying a failing dependency.
- **Blast radius:** some requests are refused on purpose. Decide which (lowest priority first) and say how many.
- **Verify:** accepted requests succeed at baseline latency, and the refused share is measured and stated in the update.
- **Undo:** lift the limit in steps as capacity returns.

Technical steps: `/platform-kubernetes:kubernetes` for a workload's rollback and scaling, `/platform-gitops:fluxcd` when a reconciler delivers it, `/platform-kubernetes:debug` to find which layer or side is healthy, `/platform-cloud-ops:observability` to verify. Flag services, gateways and load balancers are changed by the people who operate them, from the proposal block.

If none of these has its evidence, do not pick one by guess. Keep diagnosing with `/platform-kubernetes:debug` and say in the next update that the cause is not yet known. A restart without a hypothesis is not a mitigation: it destroys evidence and the failure usually returns.

### The proposal block

Every action that changes a system is proposed in this shape, and nothing runs until the incident commander says yes. One yes covers one action.

Six fields: the proposed action, the evidence, the blast radius, how to verify (a signal, a threshold and a time limit), how to undo, and what happens if it does not work. Then the question: proceed, yes or no, or choose another. The command's `mitigate` mode shows a filled-in block. On "no", the decision and its reason are recorded like any other.

Verify on the signal users feel, the one that set the severity. If it has not improved by the stated time, stop and reconsider. Do not stack a second mitigation on an unverified first: two overlapping changes make both the recovery and the postmortem unreadable.

### Problem: the rollback is undone a few minutes later

**Symptoms:**
- The error rate recovers after a manual rollback, then returns.
- The Deployment is back on the failing image, and nobody ran a command.

**Evidence to collect:**

```bash
flux get kustomizations -A
kubectl rollout history deployment/<name> -n <namespace>
```

The first shows which Git revision the reconciler last applied. The second shows a new revision that no responder created.

**Root cause:** the workload is owned by a GitOps reconciler. Git still declares the failing version, so the next reconciliation of the Flux Kustomization puts it back. A manual rollback of a reconciled resource is temporary by design. A HelmRelease differs: Flux corrects a manual change there only when `driftDetection.mode` is `enabled`; `/platform-gitops:fluxcd` covers it. The durable rollback is the Git revert either way.

**Fix:** make the rollback in Git. Revert the release commit through the team's normal merge path and let the reconciler apply it. If the revert cannot merge quickly enough, pause reconciliation first. Suspend, undo and resume each change the system, so each is proposed and confirmed separately; the status check only reads:

```bash
flux suspend kustomization <name>
kubectl rollout undo deployment/<name> -n <namespace>
kubectl rollout status deployment/<name> -n <namespace>
# after the revert commit has merged:
flux resume kustomization <name>
```

**Blast radius:** suspending a Kustomization stops reconciliation of every resource it manages, not only this Deployment. Other changes merged in the meantime wait until it is resumed.

**Validation:** `flux get kustomizations -A` shows the Kustomization ready on the revert commit, and the error rate stays at baseline through one full reconcile interval.

**Prevention:** the service runbook says that rollback means a Git revert, and how long the pipeline takes on a revert commit.

**Rollback:** re-apply the reverted commit once the fix is in. A suspended Kustomization is a temporary change: it is listed in the timeline header with an owner, and the incident does not close while it is still suspended.

---

## Stakeholder updates

**Problem:** updates arrive at random intervals, each in a different shape, mixing guesses with facts. Stakeholders start asking responders directly, which slows the response.

**Fix:** one shape, every time, on a known cadence, from one voice.

```
[SEV-2] [Mitigating] checkout-api, eu-west-1: card payments failing for about 18% of checkouts

Impact: Since 14:28 UTC, about 18% of checkout requests in eu-west-1 fail at the payment step. Browsing and baskets work. Other regions are not affected.
What we know: The failures began four minutes after checkout-api v2.31.0 was deployed to eu-west-1. The cause is not yet confirmed.
What we are doing: Rolling checkout-api back to v2.30.4. Started 14:42 UTC.
Next update: 15:10 UTC, or sooner if this changes.
```

The headline carries severity, status, component and the impact in one clause. **Impact** is what users experience, with a number and a start time in UTC, not the internal symptom. **What we know** takes only statements that have an evidence line in the timeline, and states unknowns as unknown. **What we are doing** names the current action and when it started, with no promise about duration. **Next update** is a clock time in UTC, at most one cadence interval away, never "soon". Status is one of Investigating, Mitigating, Monitoring, Resolved, or the team's own words for those four states. Nobody is blamed.

A customer-facing version keeps all four fields and drops component names, versions and internal hostnames. The command drafts the text; a person sends it through the team's channel or status page, and the scribe records an `update` line with the time the next one is due.

---

## Closing

**Problem:** the incident is closed on the first good graph. Twenty minutes later it is back, or a suspended reconciler is found three days later.

Close when every row holds, each with its evidence:

| Exit criterion | Evidence |
|---|---|
| The user-facing signal has been in its normal range for an observation window: 30 minutes by default, longer for an intermittent failure | The query and its value over the window |
| The alert that fired has cleared, and SLO burn is back under its threshold | Alert state |
| The system is in a known state: every temporary change is listed with an owner and the condition for removing it | Timeline header |
| The final update has gone out with status Resolved, and says when the postmortem will be available | `update` line |
| The incident commander declares it closed | `decision` line with UTC time |

A temporary change that outlives the incident (a raised replica count, a flag left off, a load limit, a failover not yet failed back) does not block closing. An unlisted one does.

Capture the same day, while it is fresh: the five times in the header; whether a change caused it, with the evidence; impact numbers as saved query results, because dashboards and high-resolution metrics age out; evidence that expires (events, logs of replaced pods, the diff of the change); what each responder saw and why each decision made sense then; and a postmortem owner with a date for the draft.

---

## The postmortem

Google's SRE book defines a postmortem as a written record of an incident, its impact, the actions taken to mitigate or resolve it, the root causes, and the follow-up actions to prevent recurrence.

**When one is due.** The book's common triggers, any one of which is enough: user-visible downtime or degradation beyond a threshold, data loss of any kind, on-call engineer intervention such as a release rollback or rerouting of traffic, a resolution time above a threshold, and a monitoring failure, which usually means the incident was found by a person. In this handbook, SEV-1 and SEV-2 always get one.

**Blameless.** The book's test: a postmortem is blameless when it identifies the contributing causes without indicting any individual or team, and assumes everyone involved had good intentions and did the right thing with the information they had. People who expect blame stop reporting what they saw, and the document loses its evidence.

| Blameful | Blameless |
|---|---|
| "The engineer deployed without checking provider latency." | "The staging provider sandbox answers in 80 ms at p99; production answers in 620 ms. A 500 ms timeout passed every pre-production test." |
| "Root cause: human error." | "Four conditions together let a default change reach all traffic in a region." |

**Contributing factors, not one root cause.** An incident in a system with tests, review and staged rollout needed several things to be true at once. Naming one hides the others, and the others are where the cheaper fixes usually are. For each factor, ask what made that action reasonable at the time; the answer is usually the next factor. Write roles, not names.

**Action items that can be finished.**

| Type | Question it answers | Example |
|---|---|---|
| `prevent` | What stops this class of failure from happening? | Set the provider client timeout explicitly in configuration |
| `detect` | What makes us notice sooner, or points at the cause? | Alert when the provider client timeout ratio exceeds 2% for 2 minutes |
| `mitigate` | What makes the next one smaller or shorter? | Document the Git-revert rollback in the service runbook |

Each item has one owner, a due date that is a date, a tracking link, and an end state someone else can verify. Prefer changing the system to asking people to be more careful: Google's SRE workbook notes that changing human behaviour is less reliable than changing automated systems and processes. A list made only of `mitigate` items leaves the failure free to recur.

The three types are this handbook's choice. Google's own examples use a wider set (`investigate`, `prevent`, `mitigate`, `repair`, `detect` in the workbook; `mitigate`, `prevent`, `process`, `other` in the book's example).

**Review.** A postmortem that nobody reviewed changes nothing. Name reviewers, at least one from outside the team, and record the outcome. After review, the action items go into the team's tracker.

### Postmortem template

```markdown
# Postmortem: checkout-api payment failures in eu-west-1, 2026-11-18

| Field | Value |
|---|---|
| Status | Draft, in review |
| Incident | 2026-11-18-checkout-api-5xx, SEV-2 |
| Author | Payments on-call engineer |
| Reviewers | Payments platform lead; one engineer from outside the team |
| Timeline file | timeline.md |

## Summary

Three or four sentences for a reader outside the team: what happened, to whom,
for how long, and how it was stopped.

## Impact

| Measure | Value | Source |
|---|---|---|
| Duration of user impact | 21 minutes, 14:28Z to 14:49Z | Timeline header |
| Failed requests | 6,180 of 41,200 checkout requests (15.0%); peak 18.4% | Saved query, 14:28Z to 14:49Z |
| Users affected | About 4,900 customers (estimate) | Distinct sessions with a 5xx in the window |
| Time to restore | 21 minutes from start, 18 from detection | Timeline header |

## Timeline

| Time (UTC) | Event |
|---|---|
| 14:24Z | checkout-api v2.31.0 finished deploying to eu-west-1 |

## Contributing factors

1. **A condition of the system, stated as a fact.** What it allowed. Evidence: where to find it.

## What went well

- What limited the impact or sped up the response, so it is kept on purpose.

## What went poorly

- What slowed detection or recovery.

## Where we got lucky

- What would have made this worse on another day.

## Action items

| Action | Type | Owner | Due | Tracking |
|---|---|---|---|---|
| Set the payment-provider client timeout explicitly in checkout-api configuration | prevent | Checkout team | 2026-11-27 | PAY-1844 |
| Alert when the provider client timeout ratio exceeds 2% for 2 minutes | detect | Checkout team | 2026-12-02 | PAY-1845 |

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
```

The complete worked file is `https://github.com/nitinjain999/platform-skills/blob/v2.0.1/examples/incident-response/postmortem-template.md`.

---

## Feeding DORA

`/platform-cloud-ops:dora` derives two of its metrics from incident data (see [dora.md](dora.md)). Both inputs are in the timeline header.

| Timeline header | Handbook metric it feeds | How |
|---|---|---|
| Caused by a change: yes | Change Failure Rate, `dora:change_failure_rate:ratio30d` | Each incident attributed to a deploy sets `dora_incident_caused_by_deploy`; the rule divides those by production deploys over 30 days |
| Started or detected, and mitigated or resolved | MTTR, `dora:mttr_seconds:p50` | `dora_incident_duration_seconds` is the incident's duration; the rule takes the 30-day median |

What to get right:

- **Attribute with evidence, including "no".** An incident caused by a failed disk or an upstream outage is not a failed change. Recording "unknown" as "no" lowers the rate dishonestly; recording everything as "yes" hides which changes are risky.
- **Say which two times the duration uses, and keep using them.** An incident tool usually measures from its trigger to its resolve event, which includes the observation window. Started to mitigated is the time users were affected. Either is defensible. Mixing them across incidents is not.

DORA's own names have moved on, and the handbook's dora guide still uses the earlier ones. As of the DORA guide updated 2026-01-05 there are five software delivery metrics. The two this guide feeds are defined there as:

- **Change fail rate:** "The ratio of deployments that require immediate intervention following a deployment."
- **Failed deployment recovery time:** "The time it takes to recover from a deployment that fails and requires immediate intervention." DORA's history of the metrics records that this replaced "time to restore service" in 2023, because the older definition did not separate failures caused by a change from other failures.

A fifth metric, deployment rework rate, was added in 2024: "The ratio of deployments that are unplanned but happen as a result of an incident in production." The handbook does not measure it yet; the postmortem template's "Unplanned deployment made to recover" line records what it would need.

Under these definitions only incidents a deployment caused count toward recovery time, while the handbook's MTTR rule takes every incident it is sent. A careful "Caused by a change" keeps both readings available.

---

## From action item to chaos experiment

**Problem:** the action item "add an alert for provider timeouts" is closed when the alert rule merges. Nobody has seen it fire.

**Fix:** a `detect` or `mitigate` item is proven when the failure is injected again and the system does what the item promised. Hand it to `/platform-cloud-ops:chaos experiment` with three things taken from the postmortem (see [chaos.md](chaos.md)):

| The chaos command needs | Taken from | Worked example |
|---|---|---|
| Steady-state hypothesis | The user-facing signal that set the severity | checkout 5xx ratio under 1% |
| Fault | The contributing factor, reproduced | 700 ms of latency on egress from checkout-api to the payment provider, for 5 minutes |
| Pass condition | The action item's promise | The provider-timeout alert fires within 3 minutes, and the 5xx ratio is back under 1% within 2 minutes of the fault ending |

Then the action item's end state becomes "the experiment passes", which a reviewer can check.

**Blast radius and rollback:** an experiment reproduces an outage on purpose. Run it in staging first, scoped to one namespace and one label selector; production needs a change window. Experiments are time-bound, and the chaos guide gives the manual abort.

Not every factor can be injected: a missing runbook section is tested by a GameDay walk-through, not by a fault.

---

## When the process itself fails

| Symptom | Likely cause | Fix | Prevention |
|---|---|---|---|
| Two people make conflicting changes | No named commander, or responders not named | Stop. Name one commander. List what was changed, in the timeline | Declare at the first sign, with names |
| A cause is announced, then withdrawn | A hypothesis was written as a finding | Correct it in the next update, plainly | "What we know" takes only lines that have evidence |
| The timeline has a 20-minute hole | The scribe was also fixing | Fill it now from chat and command history, marking each time's source | Let the command draft the lines; hand scribe to the next person who joins |
| The postmortem's action items are still open months later | No owner, no date, or not in the tracker | Assign each one or delete it in a review | Tracking links in the table; review the open ones on a fixed schedule |

---

## Platform Rules

- Ask before anything that changes a system, one action at a time, with evidence, blast radius, verification and undo stated.
- Record every decision, action and result in the timeline with a UTC time.
- Never state a cause as fact without the evidence line beside it.
- Keep secrets and customer data out of the timeline, the updates and the postmortem.
- Restore service before finding the root cause, and preserve evidence before restoring.
- Close on evidence, with every temporary change listed, and give every action item an owner, a date and a type.

---

## Sources

Fetched and checked on 2026-12-12.

- Google, Site Reliability Engineering, "Managing Incidents": https://sre.google/sre-book/managing-incidents/
- Google, Site Reliability Engineering, "Postmortem Culture: Learning from Failure": https://sre.google/sre-book/postmortem-culture/
- Google, Site Reliability Engineering, "Example Postmortem": https://sre.google/sre-book/example-postmortem/
- Google, The Site Reliability Workbook, "Postmortem Culture": https://sre.google/workbook/postmortem-culture/
- DORA, "DORA's software delivery performance metrics": https://dora.dev/guides/dora-metrics/
- DORA, "A history of DORA's software delivery metrics": https://dora.dev/insights/dora-metrics-history/
- PagerDuty Incident Response guide, "Different Roles": https://docs.pagerduty.com/ops-guides/incident-response-guide/different-roles
- PagerDuty Incident Response guide, "Severity Levels": https://docs.pagerduty.com/ops-guides/incident-response-guide/severity-levels

The PagerDuty guide was published at response.pagerduty.com; those addresses now redirect to the pages above.
