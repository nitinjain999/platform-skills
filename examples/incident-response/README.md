# Incident Response Examples

Status: Draft

Two Markdown templates for the `/platform-skills:incident-response` command: the timeline kept while an incident is open, and the blameless postmortem written from it afterwards. Both are filled in with one worked incident (payment failures on `checkout-api` in eu-west-1) so the shape and the level of detail are visible. Replace the sample values with your own.

Preview in 2.0.0: a first draft, not yet exercised in a live incident. Report problems as issues.

## Files

| File | Description |
|---|---|
| `timeline-template.md` | Incident header (severity, roles, the five times, temporary changes) and the timeline table: one line per decision, action and result, in UTC, each with its evidence or source |
| `postmortem-template.md` | Summary, impact with numbers, timeline, contributing factors, what went well, what went poorly, where we got lucky, action items with owner, due date and type, the delivery metrics record, and the review log |

## Quick start

1. Copy `timeline-template.md` into the repository that owns the affected service, at a path of your choice. The command suggests `docs/incidents/<date>-<service>-<symptom>/timeline.md`.
2. Open the incident. The command sets the severity, names the roles and writes the first lines:

   ```
   /platform-skills:incident-response start checkout returns 502 for some users in eu-west-1 since 14:28 UTC
   ```

3. Keep the file open for the whole incident. Every other mode reads it and appends to it:

   ```
   /platform-skills:incident-response mitigate docs/incidents/2026-11-18-checkout-api-5xx/timeline.md
   /platform-skills:incident-response update docs/incidents/2026-11-18-checkout-api-5xx/timeline.md
   /platform-skills:incident-response close docs/incidents/2026-11-18-checkout-api-5xx/timeline.md
   ```

4. After the incident is closed, copy `postmortem-template.md` beside the timeline as `postmortem.md` and write it from the timeline:

   ```
   /platform-skills:incident-response postmortem docs/incidents/2026-11-18-checkout-api-5xx/timeline.md
   ```

## What to keep out of both files

Secrets (tokens, passwords, connection strings) and customer data (names, emails, account or card numbers). Write `[REDACTED]` or a count. If the repository is public or widely readable, keep incident files somewhere private and link to them.

## What these files are not

They do not replace a paging tool, a status page or an issue tracker. The timeline records where the team coordinated and which updates were sent; the postmortem's action items carry links to the tracker where they are followed up.

## See Also

- [Incident response reference](../../references/incident-response.md): severity, roles, the mitigation decision table, the update shape, exit criteria and the postmortem method
- [DORA metrics reference](../../references/dora.md): how incident duration and "caused by a change" become Change Failure Rate and MTTR
- [Chaos engineering reference](../../references/chaos.md): turning a postmortem action item into an experiment
- [Chaos GameDay runbook](../chaos/gameday-runbook.md)
