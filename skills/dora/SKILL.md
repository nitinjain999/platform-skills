---
name: dora
description: "Instrument, chart, benchmark and debug DORA delivery metrics with GitHub Actions, Prometheus and Grafana. Use when asked for delivery metrics, deployment frequency, lead time, change failure rate or MTTR, a DORA dashboard, an Elite to Low rating of a team, or why change failure rate reads 0%."
argument-hint: "[instrument|dashboard|benchmark|debug] [description or file path]"
title: "DORA Metrics Command"
sidebar_label: "dora"
custom_edit_url: null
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

[//]: # (full-plugin-only)

   Example deploy event step:
   ```yaml
   - name: Push DORA deploy metrics
     if: success()
     env:
       PUSHGATEWAY_URL: ${{ secrets.PUSHGATEWAY_URL }}
       REPO: ${{ github.repository }}
     run: |
       DEPLOY_TS=$(date +%s)
       # Lead time from first commit in this batch — requires fetch-depth: 0 in checkout.
       FIRST_COMMIT_TS=$(git log --reverse --format="%ct" origin/main..HEAD | head -1)
       FIRST_COMMIT_TS=${FIRST_COMMIT_TS:-$DEPLOY_TS}
       LEAD_TIME=$((DEPLOY_TS - FIRST_COMMIT_TS))
       INSTANCE="${REPO//\//_}"
       # Write the metrics to a file, then push the file. The text format needs
       # a newline after the last line, which the heredoc provides.
       cat > dora-deploy.prom <<EOF
       # TYPE dora_deployment_timestamp gauge
       dora_deployment_timestamp{repo="${REPO}",env="production"} ${DEPLOY_TS}
       # TYPE dora_lead_time_seconds gauge
       dora_lead_time_seconds{repo="${REPO}",env="production"} ${LEAD_TIME}
       EOF
       curl --fail --data-binary @dora-deploy.prom "${PUSHGATEWAY_URL}/metrics/job/dora/instance/${INSTANCE}"
   ```

[//]: # (/full-plugin-only)

5. Warn: Change Failure Rate requires incident source integration — a rate of 0% without incident data is a configuration gap, not a real metric. Never report 0% CFR without confirmed incident source connectivity.

**Validation:** the Pushgateway's metrics page lists `dora_deployment_timestamp` in the `dora` job's group, and the PromQL query `dora_deployment_timestamp`, run in the user's Prometheus, returns a series for the repository and environment. Allow one scrape interval (15s by default): no series yet means Prometheus has not scraped it, so wait and retry.

[//]: # (full-plugin-only)

```bash
# Confirm Pushgateway received the metric
curl -s http://pushgateway:9091/metrics | grep dora_deployment_timestamp

# Confirm Prometheus scraped it (allow up to 1 scrape interval, default 15s)
curl -s 'http://prometheus:9090/api/v1/query?query=dora_deployment_timestamp'
```
In the query response, read `.data.result[0].value[1]`. An empty `.data.result` array means Prometheus has not scraped it yet: wait 15s and retry.

[//]: # (/full-plugin-only)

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

[//]: # (full-plugin-only)

   ```bash
   curl -s 'http://prometheus:9090/api/v1/query?query=dora:deployment_frequency:rate30d'
   ```
   Read `.data.result[0].value[1]` in the response. An empty `.data.result` is a rule with no series.

[//]: # (/full-plugin-only)

2. Dashboard structure: four panels arranged in a 2×2 grid, one per DORA metric:
   - **Panel 1 — Deployment Frequency**: stat + time-series, unit: deploys/day
   - **Panel 2 — Lead Time for Changes**: stat + time-series, unit: hours (p50)
   - **Panel 3 — Change Failure Rate**: stat + time-series, unit: percentage
   - **Panel 4 — MTTR**: stat + time-series, unit: hours (p50)

   Each panel includes DORA performance band overlays as threshold regions (Elite/High/Medium/Low). A time range selector provides 30/60/90 day views.

3. Import the complete dashboard. Copy `$PLATFORM_SKILLS_HOME/examples/dora/grafana-dashboard.json` (set as described under "Where the scripts come from" below) into the user's own repository as `grafana-dashboard.json`, so the dashboard they import is a reviewed, versioned file. Then the user imports their copy in the Grafana UI: **Dashboards → New → Import**, then upload the file, as Grafana's [Import dashboards](https://grafana.com/docs/grafana/latest/dashboards/build-dashboards/import-dashboards/) page shows.

[//]: # (full-plugin-only)

   Or import it through the HTTP API. `POST /api/dashboards/db` takes the dashboard wrapped in a `dashboard` field, with `id` set to null for a new dashboard:
   ```bash
   # Wrap the dashboard model in the request body the API expects
   jq '{dashboard: (. + {id: null}), overwrite: true, message: "DORA dashboard"}' \
     grafana-dashboard.json > dora-dashboard-request.json

   # Authenticate with a Grafana service account token that has dashboards:create
   # and dashboards:write on the target folder. Paste it in your own terminal from
   # wherever you keep it; never commit it.
   curl -s -X POST http://grafana:3000/api/dashboards/db \
     -H "Content-Type: application/json" \
     -H "Authorization: Bearer YOUR_GRAFANA_TOKEN" \
     -d @dora-dashboard-request.json
   ```
   A successful response has `"status": "success"` and the dashboard `uid` (`dora-metrics`). Grafana 12 and later also offer the newer `/apis/dashboard.grafana.app` dashboard API, which replaces the legacy `/api/dashboards/*` endpoints.

[//]: # (/full-plugin-only)

4. Threshold values for each performance tier are embedded directly in the panel JSON as threshold bands. Update them in the panel `thresholds` field if your organisation uses different band definitions.

Reference: `references/dora.md` → DORA performance bands

### Where the scripts come from

Steps that copy or run a script from the platform-skills repository use `$PLATFORM_SKILLS_HOME`. Set it once, before the first such step:

- If `${CLAUDE_PLUGIN_ROOT}/examples` exists (the full plugin from the platform-skills marketplace), use `${CLAUDE_PLUGIN_ROOT}`.
- Otherwise, if this skill's own directory holds an `examples/` folder (an Agent Skills install rendered by `scripts/render-skills.sh`), use this skill's directory.
- Otherwise (a plugin-directory edition, which ships no scripts), ask the user for the path of their local clone of https://github.com/nitinjain999/platform-skills, checked out at the tag for this plugin's version, and use that. If they have no clone, stop and ask them to make one. Never download a script yourself.

## Mode: benchmark

Classify current metric values against DORA performance bands.

Steps:
1. Accept current metric values — either provided directly or queried from Prometheus with the four recording rules listed under Mode: dashboard. A rule that returns no series means no data for that metric.

[//]: # (full-plugin-only)

   ```bash
   # Query current values
   curl -s 'http://prometheus:9090/api/v1/query?query=dora:deployment_frequency:rate30d'
   curl -s 'http://prometheus:9090/api/v1/query?query=dora:lead_time_seconds:p50'
   curl -s 'http://prometheus:9090/api/v1/query?query=dora:change_failure_rate:ratio30d'
   curl -s 'http://prometheus:9090/api/v1/query?query=dora:mttr_seconds:p50'
   ```
   From each response, read `.data.result[0].value[1]` (the value, as a string). An empty `.data.result` means no data for that metric.

[//]: # (/full-plugin-only)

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

[//]: # (full-plugin-only)

     ```bash
     grep -A5 '^on:' .github/workflows/*.yaml
     curl http://pushgateway:9091/-/healthy
     # value "1": scraped; "0": the scrape fails; an empty result: no such target
     curl -sG http://prometheus:9090/api/v1/query --data-urlencode 'query=up{job="pushgateway"}'
     ```

[//]: # (/full-plugin-only)

2. **Missing MTTR** (or stuck at 0)
   - Check: is the PagerDuty/OpsGenie webhook configured to send to the incident listener?
   - Check: does the webhook payload include both incident start and end timestamps?
   - Check: is the GitHub Actions workflow triggered by `repository_dispatch` events for incident lifecycle? Look for a `repository_dispatch` trigger in `.github/workflows/`.

3. **Change failure rate is exactly 0%**
   - Flag as anti-pattern: a CFR of 0% without confirmed incident source integration is a configuration gap, not a real measurement.
   - Check: is any incident source (PagerDuty, OpsGenie, Jira) connected and sending events?
   - Do not accept 0% CFR without evidence that the incident source is emitting resolved incident events.
   - No incident tool at all? The timeline header kept by `/platform-skills:incident-response` records the two facts these metrics need: the incident's duration and whether a deployment caused it.

4. **Metrics stop at a specific date**
   - Check: when each group was last pushed. Pushgateway has no timeout or TTL for pushed metrics, so a series that stops changing means the pushes stopped. `push_time_seconds` is the Unix time of the last successful push per group, `push_failure_time_seconds` of the last failed one. Both are on the Pushgateway's metrics page.

[//]: # (full-plugin-only)

     ```bash
     curl -s http://pushgateway:9091/metrics | grep -E 'push(_failure)?_time_seconds'
     ```

[//]: # (/full-plugin-only)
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

After completing this task, offer to log errors and learnings with `/platform-skills:self-improve log`, and run it only after the user says yes.
