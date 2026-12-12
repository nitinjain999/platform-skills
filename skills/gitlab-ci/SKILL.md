---
name: gitlab-ci
description: "Preview: write, review, secure and debug GitLab CI/CD pipelines in .gitlab-ci.yml. Use when fixing a GitLab pipeline, a job is stuck pending or missing, a pipeline runs twice, the cache never hits, or cloud keys sit in CI variables. Not for GitHub workflows: use github-actions for that."
argument-hint: "[review|generate|secure|debug|migrate] [path to .gitlab-ci.yml, error message or description]"
title: "GitLab CI Command"
sidebar_label: "gitlab-ci"
custom_edit_url: null
---

# GitLab CI Command

Preview in 2.0.0: a first draft, checked against the GitLab documentation for 19.7 on 2026-12-12 but not yet exercised against a live GitLab project. Report problems as issues.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

Structured guidance for reviewing, generating, securing, debugging and migrating GitLab CI/CD pipelines defined in `.gitlab-ci.yml`.

Input: `$ARGUMENTS`

## Activation

```
/platform-skills:gitlab-ci review    # findings by severity for an existing .gitlab-ci.yml
/platform-skills:gitlab-ci generate  # build, test and deploy pipeline with environments for a named stack
/platform-skills:gitlab-ci secure    # id_tokens (OIDC), protected and masked variables, job token, pinned includes, forks
/platform-skills:gitlab-ci debug     # pending job, missing job, duplicate pipeline, cache miss, needs error, YAML error
/platform-skills:gitlab-ci migrate   # concept mapping between GitHub Actions and GitLab CI/CD
```

---

## Interactive Wizard (fires when no mode is provided)

When invoked with no arguments, ask before proceeding:

**Q1 — Mode?**
```
What do you need?
  1. review    — read a .gitlab-ci.yml and report findings by severity
  2. generate  — a build, test and deploy pipeline with environments
  3. secure    — OIDC in place of stored keys, variables, job token, includes, fork merge requests
  4. debug     — a job that is pending or missing, a pipeline that runs twice, a cache that never hits
  5. migrate   — map GitHub Actions concepts to GitLab CI/CD, or the reverse

Enter 1–5 or mode name:
```

**Q2 — Context** (after mode selected):
- **review**, **secure**: `Path to the .gitlab-ci.yml, or paste it. GitLab.com, Self-Managed or Dedicated, and which tier?`
- **generate**: `Which stack (language, build tool, where it deploys)? Which environments, and which one needs a manual gate?`
- **debug**: `Paste the exact message and say where it appears (pipeline page, job log, pipeline editor, merge request).`
- **migrate**: `Which direction, and paste one workflow or pipeline file to start from.`

---

## Rules for every mode

- Read `references/gitlab-ci.md` before responding.
- Reading and reviewing files needs no question. A change to a project setting (CI/CD variables, protected branches, protected environments, the job token allowlist, runners) or to a cloud trust policy is shown with its blast radius, verification and rollback, and is left for the user to make or confirm. Ask before committing or pushing a changed `.gitlab-ci.yml`: a push starts a pipeline.
- Never ask the user to paste a variable value, token or key, and never add a command that prints the job's environment, or one variable from it, to inspect variables: masking does not stop a job from printing a value in altered form.
- State the tier when a feature needs one. The `secrets` keyword and protected environments are Premium and Ultimate; the other keywords this skill writes carry no tier limit in the CI/CD YAML reference.
- `YOUR_NODE_IMAGE_DIGEST`, `YOUR_AWS_ACCOUNT_ID` and `YOUR_GROUP` are placeholders. Ask for the real values; do not guess them.
- Validate before handing a file back: in the project, **Build > Pipeline editor > Validate** runs CI Lint, and its simulation also evaluates `rules` and `needs`. The GitLab CLI has a lint command, documented at <https://docs.gitlab.com/cli/ci/lint/>; do not write install commands for it.

---

## Mode: review

**Triggers:** review pipeline, audit .gitlab-ci.yml, only/except, slow pipeline, pipeline best practices

Read the file and every local file it includes. Report findings in this table, highest severity first, each with the job name and line, then offer a patch.

| Severity | Finding | Why it matters | Fix |
|---|---|---|---|
| High | Cloud keys or other long-lived credentials used from CI/CD variables | Anyone who can run a job on a ref that receives the variable can copy it | `id_tokens` and a cloud trust policy: mode `secure` |
| High | `include:project` with no `ref` or a branch `ref`; `include:remote` without `integrity`; a component at `~latest` or a branch | `ref` defaults to the `HEAD` of the other project, so its next commit runs in this pipeline | Full 40-character commit SHA, a released component version, `integrity` for remote files |
| High | Deploy job with no `environment` or no `resource_group` | Two pipelines can deploy at once and nothing records what is live | Add both; keep deploy jobs `interruptible: false` |
| Medium | `only` or `except` | Deprecated; kept for compatibility and could be scheduled for removal in a future major milestone | `rules` with `if`, `changes`, `exists` |
| Medium | Jobs use `rules` and there is no `workflow:rules` | A push to a branch with an open merge request starts a branch pipeline and a merge request pipeline | The `workflow:rules` block in mode `generate` |
| Medium | `image` or `services` by tag | A tag can move; `<image-name>@<digest>` cannot | Pin by digest; signing and provenance: `/platform-skills:supply-chain` |
| Medium | Build and test jobs without `interruptible: true` | Auto-cancel of redundant pipelines cannot stop them when a newer commit arrives | Set it in `default`, override to `false` on deploy jobs |
| Medium | `cache` with no `key`, or one `key` for different `paths` | Every job without a key shares the cache named `default`; same key with different paths overwrites | `cache:key:files` on the lockfile; `policy: pull` on jobs that only read |
| Low | `artifacts` with no `expire_in` | Expiry falls back to the instance-wide setting | Set `expire_in` per job |
| Low | Stage order makes a job wait for unrelated jobs, or `needs` names a job whose `rules` can remove it | Stages run one after another; a needed job that is absent fails pipeline creation with `does not exist in the pipeline` | `needs` (at most 50 jobs), `needs: []` to start at once, `optional: true` on the entry |

---

## Mode: generate

**Triggers:** create a pipeline, new .gitlab-ci.yml, build test deploy, environments, staging and production

Ask for the stack and the environments, then adapt this shape (Node.js service `payments-api` shown). Add `deploy-production` as a copy of `deploy-staging` with `needs: [deploy-staging]`, its own `resource_group` and `environment`, and `when: manual` under its rule; the full job is in the reference.

```yaml
workflow:
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"   # merge request pipeline when a merge request is open
    - if: $CI_COMMIT_BRANCH && $CI_OPEN_MERGE_REQUESTS
      when: never                                        # no second, branch pipeline for the same push
    - if: $CI_COMMIT_BRANCH

default:
  image: node@sha256:YOUR_NODE_IMAGE_DIGEST
  interruptible: true          # a newer commit may cancel build and test jobs

stages: [build, test, deploy]

build:
  stage: build
  script:
    - npm ci --cache .npm --prefer-offline
    - npm run build
  cache:
    key:
      files: [package-lock.json]
    paths: [.npm/]
  artifacts:
    paths: [dist/]
    expire_in: 1 week

unit-test:
  stage: test
  needs: []                    # starts with build instead of after it
  script:
    - npm ci --cache .npm --prefer-offline
    - npm test
  cache:
    key:
      files: [package-lock.json]
    paths: [.npm/]
    policy: pull               # read the cache, never upload it

deploy-staging:
  stage: deploy
  needs: [build, unit-test]
  interruptible: false
  resource_group: staging      # one deploy to staging at a time
  environment:
    name: staging
    url: https://staging.payments.example.com
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  script:
    - ./scripts/deploy.sh staging
```

After generating: say which jobs run in a merge request pipeline (here `build` and `unit-test`) and which only on the default branch, replace the image placeholder with a real digest, and validate with CI Lint. **Blast radius:** merging the file makes the next push to the default branch deploy to staging. **Rollback:** revert the commit and run the deploy job of the resulting pipeline. Cloud access for the deploy jobs: mode `secure`.

---

## Mode: secure

**Triggers:** OIDC, id_tokens, access keys in variables, protected variable, masked variable, CI_JOB_TOKEN, fork merge request, pinned include, CI/CD component version

| Control | What to check | Fix |
|---|---|---|
| Cloud access | Access keys stored as CI/CD variables | `id_tokens` with an `aud`, exchanged for short-lived credentials; trust policy conditioned on the `sub` claim |
| Variable scope | A deploy secret readable from any branch | **Protect variable**: available only to pipelines on protected branches or protected tags |
| Variable visibility | Values shown in logs or in the settings page | **Masked** hides the value in job logs; **Masked and hidden** also stops it being revealed in the UI, and can only be chosen when the variable is created |
| Deploy gate | Who can run a production job | Protected branches; protected environments (Premium, Ultimate) |
| Job token | Other projects reaching this one with `CI_JOB_TOKEN` | The allowlist holds only the project itself by default; add a group or project only when cross-project access is needed |
| Includes | Configuration pulled from elsewhere | Commit SHA or released version; `include:integrity` for `include:remote` |
| Fork merge requests | What an outside contribution can reach | See below |

```yaml
deploy-staging:
  id_tokens:
    GITLAB_OIDC_TOKEN:               # the name is yours to choose; GitLab puts a signed JWT in this variable
      aud: https://gitlab.com        # must match the audience the cloud provider trusts
```

The job passes that token to the cloud provider's token exchange (for AWS, the STS `AssumeRoleWithWebIdentity` API); the full job script is on GitLab's page for each provider, linked from the reference. On the cloud side, condition the trust on the token's `sub` claim, for example `project_path:YOUR_GROUP/payments-api:ref_type:branch:ref:main`, so only that project and branch can assume the role. **Blast radius of the cutover:** removing the stored keys breaks every job that still reads them. Add `id_tokens` first, verify one pipeline, then delete the variables and revoke the keys at the provider. **Rollback:** re-create the variable from a newly issued key, never from a copy kept aside. **Confirm with the user before any variable or trust policy change.**

**Merge requests from forks.** A merge request from a fork runs its pipeline in the fork, with the fork's CI/CD configuration, resources and variables; by default it cannot read the parent project's CI/CD variables. A parent project member can choose to run the pipeline in the parent project: it then uses the fork branch's CI/CD configuration with the parent's settings, runners and project variables, so review the diff first. Merge request pipelines from forks never get protected variables or protected runners.

Secret storage design: `/platform-skills:secrets`. A credential already committed or printed in a job log: `/platform-skills:kingfisher`. Image signing and provenance: `/platform-skills:supply-chain`.

---

## Mode: debug

**Triggers:** stuck, pending, no runner, job missing, pipeline did not run, two pipelines, duplicate pipeline, cache not restored, does not exist in the pipeline, invalid YAML, CI Lint

Answer in the handbook's shape: **Problem, Evidence to collect, Common causes, Fix, Prevention, Rollback.** Collect evidence before proposing a fix. Full runbooks: `references/gitlab-ci.md` → Troubleshooting.

| Symptom | First evidence | Usual cause |
|---|---|---|
| Job stays pending, then fails with `stuck_pending_no_matching_runners` | The job's `tags` and the runners the project can use | A runner must be assigned every tag the job lists, and none is. GitLab drops the job after 1 hour |
| A job is missing from the pipeline, or no pipeline starts | CI Lint simulation; the job's `rules` and `workflow:rules` | No rule matched, so the job was not added; a pipeline with no jobs (or only `.pre` and `.post` jobs) does not run |
| Two pipelines for one push | The pipeline list: one branch pipeline and one merge request pipeline | Jobs use `rules` and there is no `workflow:rules` to pick one pipeline type |
| Cache never restored | `cache:key` and `cache:paths` of the writing job and the reading job, and which runner ran each | Different `key`, several runners without a distributed cache, or a protected and an unprotected ref (caches are separate unless `cache:unprotect` is set) |
| `'unit_tests' job needs 'compile' job, but 'compile' does not exist in the pipeline` | The `rules` of the needed job | `rules` removed the needed job; add `optional: true` or align the rules |
| `This GitLab CI configuration is invalid`, `config contains unknown keys` | CI Lint, which names the job and keyword | A misspelled keyword, or wrong spacing or indentation |

Anything else: `/platform-skills:debug`. A failing GitHub workflow: `/platform-skills:github-actions debug`.

---

## Mode: migrate

**Triggers:** migrate from GitHub Actions, move to GitLab CI, convert workflow, equivalent of runs-on, equivalent of uses

| GitHub Actions | GitLab CI/CD | Note |
|---|---|---|
| Workflow files under `.github/workflows` | `.gitlab-ci.yml` | One entry file; split it with `include` |
| `on` | `workflow:rules` and per-job `rules` | Pipelines start on Git events; rules decide which jobs are added |
| `jobs` | `stages` and jobs | Jobs in one stage run in parallel; `needs` builds a graph across stages |
| `runs-on` | `tags` | Tags select a runner |
| `steps` and `run` | `script` | A YAML array, one command per entry |
| `uses` | `include` (files, templates, CI/CD components) | Pin the version in both systems |
| `env` | `variables` | Global or per job; also set in the UI |

Convert one workflow at a time, validate each result with CI Lint, and move secrets by issuing new ones in GitLab, never by copying values out of GitHub. The longer table (container images, matrix, artifacts, cache, conditionals) is in the reference. Work on the GitHub side: `/platform-skills:github-actions`.

---

## Reference

Full guidance: `references/gitlab-ci.md`

- GitHub workflows: `/platform-skills:github-actions`. Secret storage: `/platform-skills:secrets`
- Image signing and provenance: `/platform-skills:supply-chain`. Leaked credentials: `/platform-skills:kingfisher`
- Not covered in this draft: runner installation and autoscaling, parent-child and multi-project pipelines, merge trains, GitLab Secrets Manager, security scanning templates, writing your own CI/CD components.
