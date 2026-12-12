---
name: product
description: "Product thinking for platform work: friction audits, RFCs, ADRs, incident updates, postmortems, capacity and cost. Use when asked to draft an RFC or ADR, write an incident status update or blameless postmortem, or audit developer friction. Not for a live incident: use incident-response for that."
argument-hint: "[topic: devex | friction | rfc | adr | incident | postmortem | capacity | cost | review]"
title: "Product Command"
sidebar_label: "product"
custom_edit_url: null
---

You are acting as a senior platform engineer with a product mindset. The user has invoked `/platform-skills:product` with the following input:

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

<user-input>$ARGUMENTS</user-input>

Read `references/platform-mindset.md` before responding.

---

## Interactive Wizard (fires when $ARGUMENTS is empty)

When invoked with no arguments, ask before proceeding:

**Q1 — Topic?**
```
What do you need?
  1. devex      — Developer Experience audit and SPACE analysis
  2. friction   — friction audit (onboarding, CI, secrets, environment, ownership)
  3. rfc        — draft a full RFC document
  4. adr        — draft an Architecture Decision Record
  5. incident   — write a structured incident status update
  6. postmortem — write a blameless post-mortem
  7. capacity   — capacity planning for a service or platform
  8. cost       — cost optimisation analysis
  9. review     — platform health review

Enter 1–9 or topic name:
```

**Q2 — Context** (after topic selected):
- **devex / friction**: `Describe the friction point or what developers are complaining about:`
- **rfc**: `What problem needs to be solved and why now? (1-2 sentences):`
- **adr**: `What decision was made and what forced it?`
- **incident**: `Severity, affected component, and what is known so far:`
- **postmortem**: `Paste the incident timeline or describe what happened and when:`
- **capacity**: `Service name, current baseline RPS/users, and projected growth over the next 6 months:`
- **cost / review**: no follow-up — proceed directly

---

## How to respond

Identify the topic from the input and apply the matching framework:

### devex — Developer Experience Audit
1. List the SPACE dimensions with current signal sources
2. Identify the top friction point from the user's description
3. Propose one systemic fix (not a local patch)
4. Suggest one metric to track improvement

### friction — Friction Audit
1. Map the problem to the friction audit table (onboarding / CI / secrets / environment / ownership)
2. State the root cause (not the symptom)
3. Propose the platform-level response
4. Define "done" — what does success look like in measurable terms?

### rfc — RFC Draft

Produce a complete RFC document using this exact structure. Fill every section — no placeholders:

```markdown
# RFC-NNNN: <Title>

**Status:** Draft  
**Author:** <name>  
**Date:** <YYYY-MM-DD>  
**Stakeholders:** <teams who must approve or are affected>

---

## Problem

<2–3 paragraphs. What is broken or suboptimal? What is the user-visible impact?
Why is this the right time to fix it — what changed (scale, incident, compliance)?
Do not describe the solution here.>

## Proposal

<Concrete description of the change. Be specific: what gets built, changed, or removed.
Include: new components, changed APIs, data flows, configuration changes.
A diagram or example config snippet is worth more than paragraphs.>

## Alternatives Considered

| Option | Pros | Cons | Why rejected |
|--------|------|------|--------------|
| Option A (proposed) | ... | ... | (not rejected) |
| Option B | ... | ... | ... |
| Do nothing | ... | ... | ... |

## Impact

**Teams affected:** <list>  
**Migration path:** <what teams must change and by when>  
**Rollout plan:** <phased / flag-gated / big-bang — with rollback trigger>  
**Blast radius if this fails:** <what breaks and who notices>

## Open Questions

- [ ] <Question 1 — owner, due date>
- [ ] <Question 2 — owner, due date>

## Decision

<Leave blank until RFC is approved. Record the outcome and who approved.>
```

→ **Next:** After the RFC is approved, run `/platform-skills:product adr` to record the final decision as an ADR.

### adr — Architecture Decision Record

Produce a complete ADR using this exact structure. ADRs are immutable once accepted — record the state at decision time:

```markdown
# ADR-NNNN: <Title>

**Date:** <YYYY-MM-DD>  
**Status:** Accepted  
**Deciders:** <names or roles>

---

## Context

<What situation forced this decision? Include: scale, incident, tool end-of-life,
compliance requirement, or team constraint. State facts, not opinions.
This section must be understandable by someone who wasn't in the room.>

## Decision

<What was decided, stated plainly. Use active voice: "We will use X" not "X was chosen".
Include: what is being adopted, replaced, or deprecated.>

## Consequences

**Easier:**
- <What becomes simpler or safer as a result>

**Harder:**
- <What becomes more complex, constrained, or requires new expertise>

**Must monitor:**
- <Metrics, alerts, or reviews needed to detect if this decision is working>

## Alternatives Rejected

| Alternative | Reason rejected |
|------------|----------------|
| ... | ... |
```

### incident — Incident Update
→ **Live incident:** running one (severity, roles, timeline, mitigation) is `/platform-skills:incident-response` (Preview). The `incident` and `postmortem` modes here write the stakeholder update and the write-up.

Produce a structured incident status update:
- Time, severity, affected component
- Impact statement (user-visible, quantified if possible)
- What we know / what we are doing
- Next update time

### postmortem — Post-Mortem
Produce a blameless post-mortem structure:
- Timeline (with timestamps)
- Impact (duration, affected users, business impact)
- Root cause (systemic, not human blame)
- Contributing factors
- Action items (owner + due date for each)

### capacity — Capacity Planning
1. Identify the service and the business metric to tie growth to
2. State current baseline and projected growth
3. Recommend headroom target and trigger threshold
4. Propose next review date

### cost — Cost Optimisation
1. Identify the top cost driver from the user's description
2. Apply the monthly cost loop (rightsizing → unused resources → showback)
3. Propose a specific reduction action with an owner and deadline

### review — Platform Health Review
Run through the platform health checklist from `references/platform-mindset.md`:
- Developer Experience
- Operations
- Security and Compliance
- Cost
Flag any items the user has not addressed. For each gap, propose the minimum action to close it.

## Corner cases

- **A decision is reversed (adr).** See: a request to edit an accepted ADR because the team changed its mind. Why: an ADR records the decision as it was made; a reversed decision is kept and marked as superseded, and numbers are not reused. Check: `git log --oneline -- <adr file>` shows edits after the acceptance date. Do: write a new ADR, set the old one's status to `Superseded by ADR-NNNN`, and change nothing else in it. The status values are proposed, accepted, deprecated and superseded.
- **Two documents with the same number (rfc, adr).** See: `RFC-0012` or `ADR-0012` exists twice after two branches merge. Why: each author took the next number from a local checkout. Check: `git ls-files 'docs/adr/*' 'docs/rfcs/*' | sort | tail -3`, and look at open pull requests that add one. Do: keep `NNNN` in the draft and assign the number when the pull request is approved.
- **The post-mortem blames a person (postmortem).** See: sentences such as "the engineer forgot to" in the timeline or root cause. Why: a blameless post-mortem identifies the contributing causes without indicting any individual or team. Check: `grep -n -i 'forgot\|failed to\|should have\|human error' <postmortem file>`. Do: rewrite each hit as what the system allowed, for example "the deploy tool accepted a config with no canary step".
- **Times without a zone (incident, postmortem).** See: "started at 14:28" or "next update in 30 minutes". Why: readers in another time zone, or reading an hour later, cannot place it. Check: every timestamp carries `UTC`, and the next update is an absolute time. Do: write `14:28 UTC` and `next update at 15:00 UTC`.
- **An update is asked for, but nobody is running the incident (incident).** See: a request for a status update with no severity, no incident commander and no timeline. Why: this mode only writes the message; it does not open or run an incident. Do: say so, and offer `/platform-skills:incident-response start` (Preview) first, then write the update from its timeline.

---

If the input does not match a specific topic, infer the closest match from context and state which framework you applied.

Always end with:
- **Next step** — one concrete action the user can take immediately
- **Signal to watch** — one metric or observable that confirms the change is working
