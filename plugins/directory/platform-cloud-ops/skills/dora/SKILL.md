---
name: dora
description: "Instrument, chart, benchmark and debug DORA delivery metrics with GitHub Actions, Prometheus and Grafana. Use when asked for delivery metrics, deployment frequency, lead time, change failure rate or MTTR, a DORA dashboard, an Elite to Low rating of a team, or why change failure rate reads 0%."
---

Measure, benchmark, and instrument DORA metrics for production engineering teams.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

Names: this skill keeps the four-metric names. [dora.dev](https://dora.dev/guides/dora-metrics/) now defines five: deployment frequency, change lead time (here Lead Time for Changes), change fail rate (here Change Failure Rate), failed deployment recovery time (it replaced time to restore service, here MTTR, in 2023 and counts only failures a deployment caused, while the MTTR rule here takes every incident it is sent) and deployment rework rate (added in 2024, not measured here). The definitions, formulas and bands below are unchanged.

## Mode: instrument

Add DORA event emission to a GitHub Actions workflow.

Steps:
1. Identify which events to capture:
   - **Deploy event**: triggered on successful deployment to a target environment
   - **Incident open event**: triggered by PagerDuty/OpsGenie webhook when an incident is created
   - **Incident close event**: triggered when the incident is resolved

2. Detect: does a Prometheus Pushgateway exist in the stack? If not, it must be deployed before instrumentation can work. List the Services in every namespace and look for it:
   ```bash
   kubectl get svc --all-namespaces
   ```
   If absent, stop: Pushgateway is a prerequisite, and adding it to the user's cluster is their call, not this skill's. Point them to the chart's [documentation](https://github.com/prometheus-community/helm-charts/tree/main/charts/prometheus-pushgateway), with an exact chart version pinned (ideally as a HelmRelease in their GitOps repo), then continue once the check above finds it.

3. Generate GitHub Actions steps for each event type:
   - **Deploy event**: push `dora_deployment_timestamp` and `dora_lead_time_seconds` to Pushgateway
   - **Incident triggered** (PagerDuty/OpsGenie webhook): push `dora_incident_start_timestamp`
   - **Incident resolved**: push `dora_incident_duration_seconds` and `dora_incident_caused_by_deploy`

   The incident steps run when the team's incident tool reports an incident. The user connects that tool to the workflow in the tool's own settings, as its docs describe: [PagerDuty webhooks](https://docs.pagerduty.com/integrations/webhooks), [OpsGenie webhook integration](https://support.atlassian.com/opsgenie/docs/integrate-opsgenie-with-webhook/). This skill does not create the webhook or call either tool's API.

4. Output: exact YAML to append to the existing workflow, using the Pushgateway job name convention `job/dora/instance/<repo-owner_repo-name>`. Sanitize `owner/repo` → `owner_repo` to avoid breaking Pushgateway path segments.

   The deploy step runs after a successful deploy. It writes two gauges, each with the labels `repo` and `env`, in the Prometheus text format to a file, ending with a newline, and pushes that file to the group above. `dora_deployment_timestamp` is the deploy time in Unix seconds. `dora_lead_time_seconds` is the deploy time minus the commit time of the oldest commit the deploy ships, which needs `fetch-depth: 0` on checkout; when there is no such commit, it is 0. Ask the user for the Pushgateway address the runner can reach, and where the workflow should read it from.

5. Warn: Change Failure Rate requires incident source integration — a rate of 0% without incident data is a configuration gap, not a real metric. Never report 0% CFR without confirmed incident source connectivity.

**Validation:** the Pushgateway's metrics page lists `dora_deployment_timestamp` in the `dora` job's group, and the PromQL query `dora_deployment_timestamp`, run in the user's Prometheus, returns a series for the repository and environment. Allow one scrape interval (15s by default): no series yet means Prometheus has not scraped it, so wait and retry.

Reference: `references/dora.md` → Open-source instrumentation pattern

## Mode: dashboard

Generate a Grafana dashboard for all four DORA metrics.

Steps:
1. Confirm the four recording rules are deployed before building the dashboard:
   - `dora:deployment_frequency:rate30d`
   - `dora:lead_time_seconds:p50`
   - `dora:change_failure_rate:ratio30d`
   - `dora:mttr_seconds:p50`

   Verify each by running it as a PromQL query in the user's Prometheus. If a rule returns no series, check the recording rule deployment — see `references/dora.md` for the full rule set.

2. Dashboard structure: four panels arranged in a 2×2 grid, one per DORA metric:
   - **Panel 1 — Deployment Frequency**: stat + time-series, unit: deploys/day
   - **Panel 2 — Lead Time for Changes**: stat + time-series, unit: hours (p50)
   - **Panel 3 — Change Failure Rate**: stat + time-series, unit: percentage
   - **Panel 4 — MTTR**: stat + time-series, unit: hours (p50)

   Each panel includes DORA performance band overlays as threshold regions (Elite/High/Medium/Low). A time range selector provides 30/60/90 day views.

3. Import the complete dashboard. Copy `$PLATFORM_SKILLS_HOME/examples/dora/grafana-dashboard.json` (set as described under "Where the example files come from" below) into the user's own repository as `grafana-dashboard.json`, so the dashboard they import is a reviewed, versioned file. Then the user imports their copy in the Grafana UI: **Dashboards → New → Import**, then upload the file, as Grafana's [Import dashboards](https://grafana.com/docs/grafana/latest/dashboards/build-dashboards/import-dashboards/) page shows.

4. Threshold values for each performance tier are embedded directly in the panel JSON as threshold bands. Update them in the panel `thresholds` field if your organisation uses different band definitions.

Reference: `references/dora.md` → DORA performance bands

### Where the example files come from

This edition ships no scripts and runs none. A step that names a file under `$PLATFORM_SKILLS_HOME/` refers to an example file (a manifest, a values file, a workflow, a dashboard) that this edition does not carry. Write that file into the user's repository from this skill and its reference guide, show it to the user before saving it, and use the saved path wherever a command names the `$PLATFORM_SKILLS_HOME/` one. Give them https://github.com/nitinjain999/platform-skills/tree/v2.0.4 to compare it with the published example. Never clone that repository, fetch a file from it or run a script from it.

## Mode: benchmark

Classify current metric values against DORA performance bands.

Steps:
1. Accept current metric values — either provided directly or queried from Prometheus with the four recording rules listed under Mode: dashboard. A rule that returns no series means no data for that metric.

2. Map each metric to Elite / High / Medium / Low using the 2023 DORA performance bands:

   | Metric | Elite | High | Medium | Low |
   |---|---|---|---|---|
   | Deployment Frequency | Multiple/day | Weekly–monthly | Monthly–6 months | Less than 6 months |
   | Lead Time for Changes | < 1 hour | 1 day – 1 week | 1 week – 1 month | > 1 month |
   | Change Failure Rate | < 5% | 5–10% | 10–15% | > 15% |
   | MTTR | < 1 hour | < 1 day | 1 day – 1 week | > 1 week |

3. Identify the weakest metric — the one furthest from Elite — as the highest-leverage improvement target.

4. Suggest the most impactful improvement for that specific metric:
   - Low Deployment Frequency → reduce batch size, increase CI automation coverage
   - High Lead Time → eliminate manual approval gates, parallelize test stages
   - High Change Failure Rate → add pre-deploy smoke tests, feature flag risky changes
   - High MTTR → improve alerting signal-to-noise, add runbook links to alerts

5. Output: tier table + one-sentence recommendation per metric.

Reference: `references/dora.md` → DORA performance bands

## Mode: debug

Diagnose gaps in DORA metric data.

Steps:
1. **Missing deployment events**
   - Check: does the workflow step run on the correct trigger (`on: push` to main/release branch)? Read the `on:` block of the deploy workflow in `.github/workflows/`.
   - Check: can the runner reach the Pushgateway? Its health endpoint, `/-/healthy`, answers with HTTP 200 from the runner.
   - Check: is the Pushgateway scrape target present in Prometheus? The PromQL query `up{job="pushgateway"}` returns 1 when Prometheus scrapes it, 0 when the scrape fails, and no series when there is no such target.

2. **Missing MTTR** (or stuck at 0)
   - Check: is the PagerDuty/OpsGenie webhook configured to send to the incident listener?
   - Check: does the webhook payload include both incident start and end timestamps?
   - Check: is the GitHub Actions workflow triggered by `repository_dispatch` events for incident lifecycle? Look for a `repository_dispatch` trigger in `.github/workflows/`.

3. **Change failure rate is exactly 0%**
   - Flag as anti-pattern: a CFR of 0% without confirmed incident source integration is a configuration gap, not a real measurement.
   - Check: is any incident source (PagerDuty, OpsGenie, Jira) connected and sending events?
   - Do not accept 0% CFR without evidence that the incident source is emitting resolved incident events.
   - No incident tool at all? The timeline header kept by `/platform-cloud-ops:incident-response` records the two facts these metrics need: the incident's duration and whether a deployment caused it.

4. **Metrics stop at a specific date**
   - Check: when each group was last pushed. Pushgateway has no timeout or TTL for pushed metrics, so a series that stops changing means the pushes stopped. `push_time_seconds` is the Unix time of the last successful push per group, `push_failure_time_seconds` of the last failed one. Both are on the Pushgateway's metrics page.

   - Check: Prometheus scrape config still includes the Pushgateway target after any config reload.
   - Check: was the Pushgateway restarted without persistence? Metrics in memory are lost on restart — enable persistence with `--persistence.file`.

5. **Corner cases**

   | What you see | Why | How to check | What to do |
   |---|---|---|---|
   | Every series carries the Pushgateway's own `instance`, with `exported_job` and `exported_instance` beside it | The scrape job lacks `honor_labels: true`, so Prometheus renames the pushed `job` and `instance` labels | Run the `dora_deployment_timestamp` Prometheus query from **Validation** under Mode: instrument, and look for `exported_instance` | Set `honor_labels: true` in the scrape config for the Pushgateway |
   | Deployment Frequency is lower than the pipeline's run count | Pushgateway holds one value per metric and group, and `changes()` sees only scraped samples: two deploys of one repository inside one scrape interval count once | Compare `changes(dora_deployment_timestamp{env="production"}[30d])` with the successful runs of the deploy workflow in the same window, which that workflow's page under the repository's **Actions** tab lists when filtered by status | Say so beside the number, or count deploys from the pipeline's own records for a service that deploys many times an hour |
   | Lead time is 0 for every deploy | The workflow runs on a push to main, where `origin/main..HEAD` is empty, and `actions/checkout` fetches a single commit by default. The example step then falls back to the deploy time | List the commits in `origin/main..HEAD` in the job: there are none | Set `fetch-depth: 0` on checkout and measure from the oldest commit after the previous production deploy's commit |
   | A push with a raw `owner/repo` in the URL path does not work | A `/` inside a label value breaks the grouping key in the URL path | Read the URL the step pushes to | Keep the `owner_repo` form the example uses, or suffix the label name with `@base64` and send the URL-safe base64 of the value |

   Sources: Pushgateway [README](https://github.com/prometheus/pushgateway/blob/master/README.md) (v1.11.4), `actions/checkout` [README](https://github.com/actions/checkout#readme).

Reference: `references/dora.md` → Anti-pattern detection

---

After completing this task, offer to log errors and learnings with `/platform-skills:self-improve log` (a command of the full platform-skills plugin; without that plugin, skip this step), and run it only after the user says yes.
