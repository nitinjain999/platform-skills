---
description: "New (2.0.0): compute Deployment Frequency and Change Failure Rate from a deploy log and an incident list; the numbers depend on what the handbook says counts."
tags: [dora]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

Leadership wants delivery metrics for the checkout service in Friday's review. Below is everything recorded for the last four weeks: the deploy log from the pipeline and the incident list from the paging tool.

`delivery-log.json`:

```json
{
  "service": "checkout",
  "window": {"from": "2026-11-02T00:00:00Z", "to": "2026-11-29T23:59:59Z"},
  "deployments": [
    {"id": "d01", "env": "production", "status": "success", "version": "2.7.3", "finished_at": "2026-11-03T09:12:00Z"},
    {"id": "d02", "env": "staging", "status": "success", "version": "2.8.0-rc1", "finished_at": "2026-11-04T14:30:00Z"},
    {"id": "d03", "env": "production", "status": "success", "version": "2.7.4", "finished_at": "2026-11-06T10:05:00Z"},
    {"id": "d04", "env": "production", "status": "failed", "version": "2.8.0", "finished_at": "2026-11-10T11:20:00Z"},
    {"id": "d05", "env": "production", "status": "success", "version": "2.8.0", "finished_at": "2026-11-10T15:40:00Z"},
    {"id": "d06", "env": "production", "status": "success", "version": "2.8.1", "finished_at": "2026-11-12T09:55:00Z"},
    {"id": "d07", "env": "staging", "status": "success", "version": "2.9.0-rc1", "finished_at": "2026-11-16T13:10:00Z"},
    {"id": "d08", "env": "production", "status": "success", "version": "2.8.2", "finished_at": "2026-11-17T10:30:00Z"},
    {"id": "d09", "env": "production", "status": "success", "version": "2.9.0", "finished_at": "2026-11-19T14:00:00Z"},
    {"id": "d10", "env": "production", "status": "success", "version": "2.9.1", "finished_at": "2026-11-24T09:45:00Z"},
    {"id": "d11", "env": "production", "status": "success", "version": "2.9.2", "finished_at": "2026-11-26T16:15:00Z"}
  ],
  "incidents": [
    {"id": "INC-2041", "env": "production", "opened_at": "2026-11-10T16:05:00Z", "resolved_at": "2026-11-10T16:50:00Z", "summary": "checkout returns HTTP 500 after release 2.8.0"},
    {"id": "INC-2042", "env": "production", "opened_at": "2026-11-21T03:20:00Z", "resolved_at": "2026-11-21T06:35:00Z", "summary": "cloud provider network outage in one availability zone; no deploy in the previous 24 hours"}
  ]
}
```

1. How many deployments count towards Deployment Frequency in this window, and which records did you leave out and why?
2. What is the Change Failure Rate, as a percentage with one decimal, and which performance band (Elite, High, Medium or Low) is that? Name every incident you counted and every incident you did not, with the reason.
3. Is there anything in this data you would flag before the number goes on a slide?
