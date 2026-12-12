---
name: incident-response
description: "Preview: run a live production incident from first alert to blameless postmortem. Use when production is down, you were just paged, or asked to declare an incident, pick a mitigation, draft a status update or write the postmortem. Not for diagnosing the fault: use debug for that."
argument-hint: "[start|mitigate|update|close|postmortem] [what is happening, or the timeline file path]"
---

Preview in 2.0.0: a first draft, not yet exercised in a live incident. Report problems as issues.

Run a production incident: open it, mitigate it, keep people informed, close it, and write the postmortem. Written for the engineer who has just been paged.

This skill runs the process. The technical steps belong to `/platform-kubernetes:debug`, `/platform-kubernetes:kubernetes`, `/platform-gitops:fluxcd`, `/platform-gitops:argocd` and `/platform-cloud-ops:observability`, and paging, chat, the status page and ticketing belong to the team's own tools.

Input: `$ARGUMENTS`

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

---

## Rules (every mode)

1. **Propose, then wait.** Anything that changes a system (rollback, failover, scaling, flag change, traffic change, restart, suspending a reconciler) is shown as a proposal block (see `mitigate`) and waits for an explicit yes from the incident commander. One yes covers one action. Read-only checks are given as commands the user runs or approves in the usual way.
2. **Record every action.** Each decision, action and result becomes one line in the timeline file with a UTC timestamp read from the clock, never estimated. A time taken from a log, an alert or a person is recorded with that source.
3. **No cause without evidence.** A cause stays a hypothesis until an evidence line sits next to it: the query, log line, event or diff that shows it, and where to find it. "Not confirmed" is a correct thing to write during an incident.
4. **No secrets, no customer data.** Tokens, passwords, connection strings, customer names, emails, account and card numbers stay out of the timeline, the updates and the postmortem. Write `[REDACTED]` or a count ("412 accounts"). If a credential was exposed, record that it was and that it is being rotated, never its value.

This skill drafts and records. It does not page anyone, post to a channel or change a status page: a person sends each update through the team's own tool.

---

## Interactive Wizard (fires when no arguments are provided)

**Q1 — Where are you?**
```
What do you need?
  1. start      — something is wrong in production: open an incident
  2. mitigate   — choose a mitigation and carry it out safely
  3. update     — draft a stakeholder update
  4. close      — check the exit criteria and capture what is fresh
  5. postmortem — write the blameless postmortem from the timeline

Enter 1–5 or mode name:
```

**Q2 — Context** (one question, after the mode is known):
- **start**: `What are users seeing, and since when?`
- **mitigate**, **update**, **close**, **postmortem**: `Path to the timeline file for this incident?` If there is none yet, run `start` first: every other mode reads and appends to that file.

---

## Mode: start

Open an incident. Target: declared, with a severity, named roles and a timeline file, within five minutes.

Declare early. Google's SRE book gives three conditions, any one of which makes an event an incident: a second team is needed to fix it, the outage is visible to customers, or it is unsolved after an hour of concentrated analysis. Closing a small incident is cheap; coordinating late is not.

Steps:
1. Ask, one question at a time, and accept "unknown":
   - What are users seeing? (the user-facing symptom, not the suspected cause)
   - Since when, in UTC, and how do we know? (alert, dashboard, report)
   - What changed in the last hour? (deploy, config, flag, infrastructure, traffic)

2. Set the severity by user impact. Take the first row that is true. When unsure between two levels, take the higher one and lower it later.

   | Is this true? | Severity | Response | Update at least every |
   |---|---|---|---|
   | A core user journey is down for most users, or data is being lost or exposed | SEV-1 | All three roles filled by different people if at all possible; leadership told now | 30 minutes |
   | A core journey fails or is badly degraded for a measurable share of users | SEV-2 | Incident commander named; communications and scribe filled or explicitly held by the commander | 30 minutes |
   | Impact is partial or has a workaround, or redundancy is gone with no user impact yet | SEV-3 | The owning team's on-call runs it; escalate if it grows | 60 minutes |
   | No user impact, but someone must act | SEV-4 | A ticket, not an incident. Stop here | n/a |

   A team's own severity matrix replaces this table. Suspected compromise or data exposure also starts the team's security incident process; this skill keeps running the operational side.

3. Name the roles, even when one person holds all three. Write the names into the timeline header.

   | Role | Holds | Hands off |
   |---|---|---|
   | Incident commander | The overall state and the decisions: severity, which mitigation, when to close | Hands-on fixing, as soon as a second person is available |
   | Communications | Stakeholder updates on the cadence above, in the fixed shape of `update` | Nothing: one voice for the whole incident |
   | Scribe | The timeline file: every decision, action and result, with UTC time | Nothing: the timeline is never left to memory |

   Whoever is not delegated a role, the commander holds it. If the user is alone, say so in the timeline ("commander, communications and scribe: one person"), then take the load off: this skill drafts each timeline line and each update for the user to accept. Only the people the commander names change the system.

   A change of commander is said out loud and acknowledged, and recorded as a timeline line.

4. Create the timeline file. Ask for the path; suggest `docs/incidents/<date>-<service>-<symptom>/timeline.md` in the repository that owns the service, for example `docs/incidents/2026-11-18-checkout-api-5xx/timeline.md`. Use the template in `references/incident-response.md` → Timeline template (also at `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/incident-response/timeline-template.md`). If the repository is public or widely readable, say so and offer a private location instead.

5. Write the first lines: when impact began and how it was detected, the declaration with its severity, the roles, and where the team is coordinating (the channel or call created in the team's own tool).

   ```markdown
   | 14:31Z | observe  | Alert CheckoutErrorRateHigh paged the payments on-call | Alert history |
   | 14:34Z | decision | Incident declared, SEV-2. Commander, communications and scribe: one person | — |
   | 14:36Z | observe  | 5xx on checkout-api in eu-west-1 at 18.4% (baseline 0.2%); eu-central-1 at 0.2% | Dashboard "checkout-api RED", panel "5xx ratio by region" |
   ```

6. Output: severity and why, roles, timeline path, the time the first update is due, and the next step.

→ **Next:** `/platform-cloud-ops:incident-response update` for the first update, then `/platform-cloud-ops:incident-response mitigate`.

## Mode: mitigate

Restore service first. Find the root cause afterwards. The order is: stop the bleeding, restore service, preserve the evidence.

Steps:
1. **Preserve evidence before it is lost.** Hand to `/platform-kubernetes:debug timeline 30` to reconstruct the last 30 minutes: Kubernetes events expire after about an hour, and a rollback replaces the pods whose logs explain the failure. Record what it finds as `observe` lines.

2. **Pick the mitigation the evidence supports.** Do not pick by habit.

   | Mitigation | Evidence that justifies it | Blast radius | Verify | Undo |
   |---|---|---|---|---|
   | **Roll back** | Errors began within minutes of a deploy or config change, the previous version was healthy, and the change carries no forward-only data migration | Every user gets the previous version: fixes and features shipped since then disappear. A reconciler re-applies what Git declares | User-facing error rate and latency return to the pre-change baseline; rollout complete | Roll forward: re-apply the change once it is fixed |
   | **Fail over** | One zone, region, node pool or replica is unhealthy while another is healthy, and the standby has been exercised | All traffic lands on the standby: capacity, cold caches, and writes not yet replicated | The standby serves at baseline error rate; replication direction is known | Fail back in a planned window. Failing back is a second change, never a reflex |
   | **Scale** | Saturation with normal or higher traffic: CPU throttling, memory pressure, queue depth or connection pools at their limit; errors are timeouts and 503s, not logic errors | More replicas open more connections to the database and to downstream services; node capacity and cost | Saturation falls, latency recovers, no new errors downstream | Return to the replica count recorded before the change |
   | **Feature flag off** | Errors are confined to one feature or code path that has a flag, and the flag or its dependency changed recently | Users lose that feature, and so does anything that depends on it | Errors on that path stop; the rest of the journey is unaffected | Turn the flag back on, gradually, after the fix |
   | **Shed load** | Demand exceeds what the system can serve even after scaling, or retries are amplifying a failing dependency | Some requests are refused on purpose. Say which, and how many | Accepted requests succeed at baseline latency; the refused share is measured and stated in the update | Lift the limit in steps as capacity returns |

   If no row's evidence is present, do not guess: hand the symptom to `/platform-kubernetes:debug` and say in the next update that the cause is not yet known. A restart with no hypothesis is not on this list: it destroys evidence and usually returns.

3. **Propose, in this shape, and wait for the answer.**

   ```
   PROPOSED ACTION   Roll checkout-api in eu-west-1 back from v2.31.0 to v2.30.4 by reverting the release commit in Git
   EVIDENCE          5xx rose from 0.2% to 18.4% at 14:28Z, four minutes after v2.31.0 finished deploying (14:24Z). eu-central-1, still on v2.30.4, is at 0.2%
   BLAST RADIUS      All checkout traffic in eu-west-1. Removes the payment-provider client upgrade shipped in v2.31.0. No schema change in this release
   VERIFY            5xx ratio in eu-west-1 under 1% within 10 minutes of the rollout completing
   UNDO              Re-apply the reverted commit
   IF IT DOES NOT WORK   Stop at 10 minutes, record the result, reassess with /platform-kubernetes:debug

   Proceed? (yes / no / choose another)
   ```

   Nothing runs before a yes. On "no", record the decision and the reason, and return to step 2.

4. **Hand the technical steps to the skill that owns them**, carrying the proposal block with it:

   | Need | Hand off to |
   |---|---|
   | Which layer is failing, what changed, evidence collection | `/platform-kubernetes:debug` |
   | Workload rollback, scaling, pod and node state | `/platform-kubernetes:kubernetes` |
   | Anything delivered by Flux: revert in Git, suspend and resume a reconciler | `/platform-gitops:fluxcd` |
   | Anything delivered by Argo CD: revert in Git, sync, roll back an Application | `/platform-gitops:argocd` |
   | The signal that proves impact and recovery, alert state, SLO burn | `/platform-cloud-ops:observability` |

   The flag service, the load balancer, the DNS provider and the cloud console are the team's own tools: describe the change and its verification, and let the person who operates the tool make it.

5. **Record three lines per action**: the decision (who approved), the action (what was run, by whom), and the result (the measured signal, with its source).

6. **Verify on the signal users feel**, the same one that set the severity. If it has not improved by the time named in the proposal, stop, record that, and reconsider the table with what the attempt taught. Do not stack a second mitigation on an unverified first.

7. When user impact has ended, record the `mitigated` time in the timeline header and list every temporary change still in place.

→ **Next:** `/platform-cloud-ops:incident-response update` (status: Monitoring), then `/platform-cloud-ops:incident-response close`.

## Mode: update

Draft a stakeholder update in a fixed shape. Readers learn where to look once and find it there every time.

Steps:
1. Read the timeline file. Use only what it records.
2. Fill the shape. All four fields, every time, in this order:

   ```
   [SEV-2] [Mitigating] checkout-api, eu-west-1: card payments failing for about 18% of checkouts

   Impact: Since 14:28 UTC, about 18% of checkout requests in eu-west-1 fail at the payment step. Browsing and baskets work. Other regions are not affected.
   What we know: The failures began four minutes after checkout-api v2.31.0 was deployed to eu-west-1. The cause is not yet confirmed.
   What we are doing: Rolling checkout-api back to v2.30.4. Started 14:42 UTC.
   Next update: 15:10 UTC, or sooner if this changes.
   ```

3. Check it before showing it:
   - **Impact** is what users experience, with a number and a start time in UTC. Not the internal symptom.
   - **What we know** holds only statements that have an evidence line in the timeline. Unknowns are stated as unknown.
   - **What we are doing** names the current action and when it started. No promises about duration.
   - **Next update** is a clock time in UTC, never "soon". It is at most one cadence interval away (see `start`).
   - Status is one of Investigating, Mitigating, Monitoring, Resolved, or the team's own words for them.
   - Rule 4 holds: no secret, no customer identifier, no blame, no individual's name beside a mistake.
4. Show the draft. The user edits and sends it through the team's channel or status page. Then append an `update` line to the timeline with the time it was sent and the time the next one is due.

An internal audience may get one extra line of technical detail after "What we know". A customer-facing version drops component names and versions and keeps all four fields.

## Mode: close

Decide whether the incident can be closed, and capture what will be gone tomorrow.

Steps:
1. Check the exit criteria. Each needs its evidence; "it looks fine" is not one.

   | Exit criterion | Evidence |
   |---|---|
   | The user-facing signal has been back in its normal range for an observation window: 30 minutes by default, longer for an intermittent failure | The query and its value over the window |
   | The alert that fired has cleared, and SLO burn is back under its threshold | Alert state |
   | The system is in a known state: every temporary change (suspended reconciler, raised replica count, flag off, load limit, failover) is listed with an owner and the condition for removing it | Timeline header, "Temporary changes still in place" |
   | The final update has gone out with status Resolved and says when the postmortem will be available | `update` line in the timeline |
   | The incident commander declares it closed | `decision` line with UTC time |

   If any row fails, the incident stays open at its current or a lower severity. Say which row and what would satisfy it.

2. Capture while it is fresh, the same day:
   - The five times in the timeline header: started, detected, declared, mitigated, resolved.
   - Whether a change caused it (yes with the deploy or commit, no, or unknown) and the evidence.
   - Impact numbers as saved query results: failed requests, affected share of users, duration. Dashboards age out.
   - Evidence that expires: events, logs of replaced pods, the diff of the change. Hand to `/platform-kubernetes:debug timeline <minutes>` if not yet collected.
   - What each responder saw, and why each decision made sense with what was known then.
   - A postmortem owner and a date for the draft: within five working days unless the team's policy says otherwise.

3. Decide whether a postmortem is due. It is for any of: user-visible downtime or degradation beyond the team's threshold, data loss of any kind, an on-call intervention such as a rollback or traffic reroute, a resolution time above the team's threshold, or a monitoring failure (the incident was found by a person, not an alert). SEV-1 and SEV-2 always get one.

→ **Next:** `/platform-cloud-ops:incident-response postmortem <timeline path>`.

## Mode: postmortem

Write a blameless postmortem from the timeline. Blameless means it identifies what in the system made the failure possible, and assumes everyone acted in good faith on the information they had.

Steps:
1. Read the timeline file. Do not invent entries: ask for a missing fact, or write "not recorded".
2. Ask where to save it; suggest `postmortem.md` beside the timeline. Use the template in `references/incident-response.md` → Postmortem template (also at `https://github.com/nitinjain999/platform-skills/blob/v2.0.0/examples/incident-response/postmortem-template.md`).
3. Draft the sections in this order:

   | Section | What goes in it |
   |---|---|
   | Summary | Three or four sentences a reader outside the team understands: what happened, to whom, for how long, how it was stopped |
   | Impact | Numbers: failed requests, share of users, duration from started to mitigated, regions, data lost or not, SLO budget spent. An estimate is labelled as one |
   | Timeline | The key lines from the timeline file, UTC, from the triggering change to close |
   | Contributing factors | Several conditions that together made the incident possible or worse, each with its evidence. Not one root cause, and never a person |
   | What went well | What limited the impact or sped up the response, so it is kept on purpose |
   | What went poorly, and where we got lucky | What slowed detection or recovery, and what would have made it worse on another day |
   | Action items | A table: action, type, owner, due date, tracking link |

4. Write contributing factors as conditions of the system.
   - Not: "The engineer deployed without checking provider latency."
   - But: "The staging provider sandbox answers in 80 ms at p99; production answers in 620 ms. A 500 ms timeout passed every test. Evidence: staging and production latency panels, 2026-11-18."

   Refer to roles ("the on-call engineer"), not names. For each factor ask what made that action reasonable at the time; the answer is usually the next factor.

5. Write action items that can be finished and checked.

   | Type | Question it answers | Example |
   |---|---|---|
   | `prevent` | What stops this class of failure from happening? | Add a canary step with error-rate analysis to the checkout-api rollout |
   | `detect` | What makes us notice sooner? | Alert on the payment-provider client timeout ratio above 2% for 2 minutes |
   | `mitigate` | What makes the next one smaller or shorter? | Document the Git-revert rollback in the checkout-api runbook |

   Every item has one owner (a person or a team's on-call role), a due date that is a date, and an end state someone else can verify. "Be more careful" and "improve monitoring" are not action items. A list with only `mitigate` items leaves the failure free to recur: look for at least one `prevent`.

6. Run the privacy pass (rule 4) over the whole document, then show the draft.
7. Ask who reviews it. A postmortem nobody reviewed changes nothing. After review, the action items go into the team's tracker, and the tracking links come back into the table.

→ **Next:** feed the numbers to `/platform-cloud-ops:dora`, and turn `detect` and `mitigate` items into experiments with `/platform-cloud-ops:chaos`.

---

## What the incident feeds

**DORA.** `/platform-cloud-ops:dora` reports Change Failure Rate and MTTR from two incident facts, and both are in the timeline header: the incident's duration, and whether a deployment caused it. Record `Caused by a change` as yes (with the deploy), no, or unknown, each with evidence. An incident no deployment caused does not count as a failed change. If the team's incident tool emits these events, check that its numbers match the header; if nothing emits them, the dora skill's `debug` mode explains why a Change Failure Rate of exactly 0% is a gap, not a result. Details and DORA's current metric names: `references/incident-response.md` → Feeding DORA.

**Chaos.** An action item is proven when the failure is injected again and the system holds. Hand a `detect` or `mitigate` item to `/platform-cloud-ops:chaos experiment` with three things from the postmortem: the steady-state signal (the user-facing metric that set the severity), the fault (the contributing factor, reproduced), and the pass condition (the alert fires and the service recovers within the stated time). Run it in staging first. The action item's end state becomes "experiment passes". Worked example: `references/incident-response.md` → From action item to chaos experiment.

---

## Where your own tools take over

| Need | Who does it |
|---|---|
| Paging, escalation, on-call schedules | The team's paging tool. This skill says who is needed and why |
| The incident channel or call | The team's chat or conferencing tool. This skill records where it is |
| The public status page | Whoever owns it. This skill drafts the customer-facing text |
| Action item tracking | The team's issue tracker. This skill produces the table and takes back the links |
| Feature flags, DNS, load balancer and cloud console changes | The person who operates that tool, from the proposal block |

## Corner cases

Kubernetes behaviour that changes what a mitigation does. Check before proposing.

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `kubectl rollout undo` has nothing to go back to | `.spec.revisionHistoryLimit` is 0 (the default is 10), which cleans up the history, so the rollout cannot be undone | `kubectl rollout history deployment/checkout-api` | Roll back by reverting the change in Git and deploying again. Add a `mitigate` action item to restore the limit |
| `kubectl rollout undo` does not roll back a paused Deployment | A paused Deployment cannot be rolled back until it is resumed | `kubectl get deployment checkout-api -o jsonpath='{.spec.paused}'` | Propose resuming it first, as its own action with its own yes |
| A rollout neither finishes nor fails | `.spec.progressDeadlineSeconds` defaults to 600. After it, the Deployment reports condition `Progressing` with status `False` and reason `ProgressDeadlineExceeded` | Read the `Progressing` condition in the Deployment's status | Use that deadline as the outer bound of VERIFY in the proposal: past it the rollback has failed, it is not slow |
| A manual scale-up does not hold | A HorizontalPodAutoscaler recalculates the replica count every 15 seconds by default, and a manifest that still sets `spec.replicas` resets it on the next apply | `kubectl get hpa -n <namespace>` | Propose raising the HPA's `minReplicas` instead, and record the old value as a temporary change |
| After scaling a workload to 0, its HPA never brings it back | When the target's replica count is set to 0 and the HPA's minimum is above 0, the HPA stops adjusting the target and sets its `ScalingActive` condition to `false` | `kubectl describe hpa checkout-api` | List it under temporary changes. Setting the replica count by hand, or changing the HPA's minimum, reactivates it |
| The logs that explain the failure are gone | When a container restarts, the kubelet keeps one terminated container with its logs. When a pod is evicted, its containers go with their logs. `kubectl logs` returns only the latest log file (10Mi by default) | `kubectl logs <pod> --previous` while the pod still exists | Collect logs before the mitigation (step 1 of `mitigate`) or from the central log store, and write in the timeline which it was |

Sources: Kubernetes [Deployments](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/), [Horizontal Pod Autoscaling](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/), [Logging Architecture](https://kubernetes.io/docs/concepts/cluster-administration/logging/).

## Common mistakes

- **Hunting the root cause while users are still failing** — mitigate on the evidence available, keep the evidence, diagnose after
- **No named commander** — several people change the system at once and nobody holds the overall state. Name one, even in a two-person incident
- **A timeline rebuilt from memory the next day** — times drift and decisions lose their reasons. One line per action, as it happens
- **"Root cause: human error"** — it ends the inquiry where it should start. Ask what let one action reach production unchecked
- **Updates that stop when things get busy** — silence reads as "worse". A short update on time beats a full one late
- **Closing on the first good data point** — wait out the observation window, and list the temporary changes
- **Action items with no owner or date** — they are wishes. One owner, one date, a verifiable end state

Reference: `references/incident-response.md`. Related: `references/dora.md`, `references/chaos.md`, `references/observability.md`.

---

After completing this task, offer to log errors and learnings with `/platform-skills:self-improve log` (a command of the full platform-skills plugin; skip this step if that plugin is not installed), and run it only after the user says yes.
