# GitLab CI/CD Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user's own terminal.

Preview in 2.0.0: a first draft, checked against the GitLab documentation for 19.7 on 2026-12-12 but not yet exercised against a live GitLab project. Report problems as issues.

Pipeline design, review, hardening and troubleshooting for `.gitlab-ci.yml`. The interactive workflow is `/platform-cicd:gitlab-ci`.

**Verified against:** the documentation source that docs.gitlab.com publishes (`doc/ci/` and `doc/api/lint.md` in `gitlab-org/gitlab`, branch `master`, whose `VERSION` file read `19.7.0-pre`), fetched on 2026-12-12. Version notes in the text ("GitLab 17.9", "GitLab 19.0") are the ones those pages state. On an older Self-Managed instance, check the keyword's history note before using it.

## Contents

- Scope and conventions
- Pipeline types and `workflow:rules`
- `rules`
- `needs`
- Cache and artifacts
- Deploy jobs
- Includes, components and images
- Keyless cloud access with `id_tokens`
- CI/CD variables
- Job token
- Merge requests from forks
- Validate with CI Lint
- GitHub Actions mapping
- Troubleshooting
- Not covered in this draft
- Further reading

## Scope and conventions

- `YOUR_NODE_IMAGE_DIGEST`, `YOUR_AWS_ACCOUNT_ID` and `YOUR_GROUP` are placeholders. Everything else is an example value (project `payments-api`, environments `staging` and `production`).
- Editing `.gitlab-ci.yml` is a file change; pushing it starts a pipeline, so the push is confirmed first. Project settings (variables, protected branches and environments, the job token allowlist, runners) and cloud trust policies are changed by the project's owner, after seeing blast radius and rollback.
- No example here reads, prints or stores a credential. Cloud access uses `id_tokens`.
- Tier limits in the CI/CD YAML reference: `secrets` (Premium, Ultimate), `needs:project` (Premium, Ultimate), `pages.path_prefix` and `pages.expire_in` (Premium, Ultimate), `dast_configuration` (Ultimate). Protected environments are Premium and Ultimate. The other keywords used here carry no tier limit.

## Pipeline types and `workflow:rules`

A push to a branch with an open merge request can start two pipelines: a branch pipeline and a merge request pipeline. Jobs that use `rules` can trigger this without naming either type. `workflow:rules` decides once, for the whole pipeline:

```yaml
workflow:
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
    - if: $CI_COMMIT_BRANCH && $CI_OPEN_MERGE_REQUESTS
      when: never
    - if: $CI_COMMIT_BRANCH
```

This runs merge request pipelines when a merge request is open for the branch and branch pipelines otherwise. Tag pipelines are not matched by it: add `- if: $CI_COMMIT_TAG` if the project releases from tags. When adding the `when: never` rule to an existing `workflow` block, append `&& $CI_PIPELINE_SOURCE == "push"` to it so triggered pipelines (source `trigger` or `pipeline`) are not blocked.

| `workflow` sub-key | Use |
|---|---|
| `workflow:rules` | Which pipelines are created at all |
| `workflow:name` | A name for the pipeline in the list |
| `workflow:auto_cancel:on_new_commit` | `conservative` (default): cancel the pipeline only if no job with `interruptible: false` has started. `interruptible`: cancel only jobs with `interruptible: true`. `none`: cancel nothing |
| `workflow:auto_cancel:on_job_failure` | Whether a failed job cancels the rest |

`interruptible` defaults to `false` and only has an effect when the project's **Auto-cancel redundant pipelines** setting is on.

## `rules`

`rules` decides whether a job is added to a pipeline. `only` and `except` are deprecated: still usable for backwards compatibility, and could be scheduled for removal in a future major milestone. Their behaviour differs from `rules`, so check each converted job.

| Sub-key | Meaning |
|---|---|
| `rules:if` | A CI/CD variable expression |
| `rules:changes` (`paths`, `compare_to`) | Files changed. Without a merge request pipeline the diff base is the previous commit, and the rule is always true for a new branch or a new tag |
| `rules:exists` | Files present in the repository |
| `rules:when` | `never`, `manual` and the other `when` values, applied when the rule matches |
| `rules:allow_failure`, `rules:variables`, `rules:needs`, `rules:interruptible` | Override those job settings when the rule matches |

```yaml
# Deprecated
deploy-staging:
  only:
    - main

# Current
deploy-staging:
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
```

## `needs`

Stages run one after another. `needs` lets a job start as soon as the jobs it names finish, across stages, and downloads their artifacts.

```yaml
lint:
  stage: test
  needs: []                # start when the pipeline is created
  script:
    - npm run lint

unit-test:
  stage: test
  needs:
    - job: build
      optional: true       # do not fail pipeline creation when rules remove build
  script:
    - npm test
```

- A job can name at most 50 jobs in `needs`.
- A needed job that `rules` removed from the pipeline fails pipeline creation unless the entry has `optional: true`.
- `needs:project` (artifacts from another project's pipeline) is Premium and Ultimate.

## Cache and artifacts

A cache speeds up a job and may be missing; an artifact is a result that later jobs and people rely on. Do not pass build output through the cache.

| Setting | Guidance |
|---|---|
| `cache:key` | Without one the key is `default`, shared by every job that has no key |
| `cache:key:files` | Key computed from a lockfile such as `package-lock.json`; the cache changes when the lockfile does |
| `cache:policy` | `pull-push` (default) downloads at start and uploads at end. `pull` for jobs that only read, `push` for the one job that builds the cache |
| `cache:fallback_keys` | Keys to try when the main key has no cache |
| `cache:unprotect` | `false` by default. `true` shares one cache between protected and unprotected branches, which lets users without access to protected branches write to the cache protected branches read |
| `artifacts:expire_in` | For example `1 week`. Unset, the instance-wide setting applies. Too short, and later jobs fail to fetch expired artifacts |

```yaml
build:
  stage: build
  script:
    - npm ci --cache .npm --prefer-offline
    - npm run build
  cache:
    key:
      files:
        - package-lock.json
    paths:
      - .npm/
  artifacts:
    paths:
      - dist/
    expire_in: 1 week
```

Cache keys get a `-protected` suffix when the pipeline runs for a protected branch or tag, or was started by a user with the Maintainer or Owner role (GitLab 18.4.5), and a `non_protected` suffix otherwise. The two kinds never share a cache while the project setting **Use separate caches for protected branches** is on, which is a security boundary. Runners share a cache only if one runner serves all the jobs, or the runners use a distributed cache or a common network directory.

## Deploy jobs

```yaml
deploy-production:
  stage: deploy
  interruptible: false           # never cancelled by a newer commit
  resource_group: production     # one job in this group at a time, across pipelines
  environment:
    name: production
    url: https://payments.example.com
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      when: manual
  script:
    - ./scripts/deploy.sh production
```

- `environment` sub-keys: `name`, `url`, `action`, `on_stop`, `auto_stop_in`, `deployment_tier`, `kubernetes`.
- `resource_group` process modes: `unordered` (default), `oldest_first`, `newest_first`, `newest_ready_first`. The mode is changed through the API, not in the YAML file.
- Protected environments (Premium, Ultimate) restrict who can run a deploy job to an environment.

**Blast radius:** a deploy job without `resource_group` can run in two pipelines at once against the same target. **Verify:** with the group set, a second pipeline's deploy job waits until the first one finishes. **Rollback:** revert the commit and run the deploy job of the resulting pipeline.

## Includes, components and images

| Source | Unpinned form | Pinned form |
|---|---|---|
| `include:project` with `file` | No `ref`: the `HEAD` of the other project | `ref` set to the full 40-character commit SHA (a short SHA can be ambiguous) |
| `include:remote` | URL only | `integrity` with the Base64-encoded SHA256 hash of the file (GitLab 17.9); a mismatch fails the pipeline |
| `include:component` | `@~latest` or a branch name | `@1.0.0` (a released version) or `@` a commit SHA |
| `image`, `services` | `<image-name>` or `<image-name>:<tag>` | `<image-name>@<digest>` |

```yaml
include:
  - project: YOUR_GROUP/ci-templates
    ref: 4f9c2e0b7a1d3c5e8f6a9b0c1d2e3f4a5b6c7d8e   # example value: use the real commit SHA
    file: /templates/node-build.yml
  - component: $CI_SERVER_FQDN/YOUR_GROUP/security-components/secret-detection@1.0.0
```

GitLab's own warning on `include:project`: no pipeline or notification fires when the included file changes, so treat it like a third-party dependency. A pipeline can have up to 150 includes by default, nested ones counted. Signing and provenance for the images a pipeline builds belong to `/platform-security:supply-chain`.

## Keyless cloud access with `id_tokens`

**Problem:** an access key stored as a CI/CD variable lives until someone rotates it, and every job that receives the variable can copy it.

**Fix:** `id_tokens` makes GitLab issue a signed JWT per job. The cloud provider exchanges it for short-lived credentials if its trust policy matches the token's claims.

```yaml
deploy-staging:
  id_tokens:
    GITLAB_OIDC_TOKEN:
      aud: https://gitlab.com
```

`aud` is required. The job then hands the token variable to the provider's token exchange (for AWS, the STS `AssumeRoleWithWebIdentity` API, which takes it as the web identity token). Copy the job script from GitLab's page for the provider (AWS, Azure, Google Cloud: see Further reading). It is not repeated here.

| Claim | Value |
|---|---|
| `sub` | Defaults to `project_path:{group}/{project}:ref_type:{type}:ref:{branch_name}` |
| `aud` | What `id_tokens:<name>:aud` sets |
| `project_id`, `namespace_id` | Stable numeric IDs; they survive renames |
| `ref_protected` | `true` when the Git ref is protected |
| `environment`, `environment_protected` | Present when the job specifies an environment |
| `runner_environment` | `gitlab-hosted` or `self-hosted` |

AWS trust policy for one project and branch on GitLab.com (the IDs are GitLab's example values):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::YOUR_AWS_ACCOUNT_ID:oidc-provider/gitlab.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "gitlab.com:sub": "project_path:YOUR_GROUP/payments-api:ref_type:branch:ref:main",
          "gitlab.com:namespace_id": "12345",
          "gitlab.com:project_id": "67890"
        }
      }
    }
  ]
}
```

The `namespace_id` and `project_id` condition keys exist only for the `gitlab.com` identity provider. On GitLab Self-Managed and GitLab Dedicated only `sub` is supported as an AWS condition key. Always condition on `sub`: the identity provider is the whole GitLab instance, so a policy without it does not tell one project's token from another's.

**Blast radius:** deleting the stored keys breaks every job that still reads them. **Order:** add `id_tokens`, verify one pipeline, delete the variables, revoke the keys at the provider. **Rollback:** issue a new key and store it as a protected, masked variable. In 19.7 `id_tokens` also has an optional `target_audience` sub-key for the token exchange API; it is not covered here.

## CI/CD variables

| Setting | Effect | Limit |
|---|---|---|
| **Protect variable** | Available only to pipelines on protected branches or protected tags | A merge request pipeline gets it only when source and target branches are both protected, in the same project, and the user can push or merge to the target |
| Visibility **Masked** (default in the UI) | The value is replaced with `[MASKED]` in job logs | Value must be one line, no spaces, 8 characters or longer. A value printed in altered form is not masked |
| Visibility **Masked and hidden** | Also cannot be revealed in the settings page again | Only when creating the variable (GitLab 17.6; instance variables 19.0) |
| File type | The job gets a path to a file holding the value | Keeps the value out of a listing of the job's environment |

GitLab states that masking is not a guaranteed way to stop malicious users reading a value. Where to keep secrets and how to rotate them: `/platform-security:secrets`. A value that reached a log or a commit: `/platform-skills:kingfisher` (a command of the full platform-skills plugin; skip this step if that plugin is not installed).

## Job token

`CI_JOB_TOKEN` is valid only while its job runs and is masked in job logs. If it leaks it can reach what the user who ran the job can reach.

- The allowlist of a project contains only the project itself by default. Adding a project lets that project's jobs authenticate here; adding a group covers every project in it and its subgroups, including ones created later.
- An allowlisted project gains no extra permissions: the user who triggers the job must still be a member with rights to the resource.
- For public or internal projects, some public resources are reachable with any project's job token unless access is limited to the allowlist.
- Fine-grained permissions can restrict a job token to named REST API endpoints.
- Runner side: avoid Docker `privileged` mode on reused machines and the `shell` executor where jobs share a machine, or one job can steal another's token.

## Merge requests from forks

| Pipeline | Runs in | Configuration | Variables and runners |
|---|---|---|---|
| Created by the fork's author | The fork | The fork's | The fork's. It cannot read the parent project's CI/CD variables |
| Started by a parent project member for the fork's merge request | The parent | The fork branch's | The parent's settings, runners and project variables, with the member's permissions |

Fork merge requests can carry code written to steal the parent's secrets before merge: review the diff before starting the second kind. Protected variables and protected runners are never available to merge request pipelines from forks. The project setting `ci_allow_fork_pipelines_to_run_in_parent_project` (projects API) turns the second kind off.

## Validate with CI Lint

| Where | What it does |
|---|---|
| **Build > Pipeline editor > Validate** tab, **Lint CI/CD sample** | Checks syntax and logic, including configuration added with `include` |
| Same tab, **Simulate a pipeline created for the default branch** | Simulates a push to the default branch; finds `needs` and `rules` problems |
| `POST /projects/:id/ci/lint` | Validates configuration sent in the request; `dry_run` simulates, `include_jobs` lists the jobs |
| `GET /projects/:id/ci/lint` | Validates the project's existing configuration; `content_ref`, `dry_run`, `dry_run_ref`, `include_jobs` |
| GitLab CLI | <https://docs.gitlab.com/cli/ci/lint/> |

CI Lint is available on every tier. The simulation needs permission to create pipelines on the branch.

## GitHub Actions mapping

| GitHub Actions | GitLab CI/CD |
|---|---|
| Workflow files under `.github/workflows` | `.gitlab-ci.yml`, split with `include` |
| `on` | `workflow:rules` and job `rules` |
| `jobs` | Jobs grouped by `stages`; `needs` for a graph |
| `runs-on` | `tags` |
| `steps`, `run` | `script` |
| `uses` | `include` and CI/CD components |
| `env` | `variables` |
| `container` | `image` |
| `strategy` with `matrix` | `parallel:matrix` |
| `actions/upload-artifact`, `actions/download-artifact` | `artifacts`; later jobs receive them |
| `actions/cache` | `cache` |
| Job conditionals | `rules` |

Move one workflow at a time and validate each with CI Lint. Issue new secrets on the target platform. The GitHub side of either direction is `/platform-cicd:github-actions`.

## Troubleshooting

### Problem 1: a job is missing, or no pipeline starts

**Evidence:** the CI Lint simulation's job list; the job's `rules`; `workflow:rules`.
**Common causes:** no rule matched; `workflow:rules` blocked the pipeline type; the jobs landed in a branch pipeline when a merge request pipeline was expected; the pipeline holds only `.pre` or `.post` jobs, which does not run.
**Fix:** add a rule for the missing case, or add the pipeline type to `workflow:rules`.
**Validation:** push to a test branch and compare the pipeline's jobs with the simulation.
**Prevention:** one `workflow:rules` block per project; reuse rule sets across jobs. **Rollback:** revert the commit.

### Problem 2: a pipeline runs twice for one push

**Evidence:** two pipelines for the same commit, one a merge request pipeline; the warning `Job may allow multiple pipelines to run for a single action`.
**Common cause:** jobs with `rules` and no `workflow:rules`.
**Fix:** the block under Pipeline types and `workflow:rules`. **Validation:** one pipeline for the next push to a branch with an open merge request. **Rollback:** revert the commit.

### Problem 3: `'unit_tests' job needs 'compile' job, but 'compile' does not exist in the pipeline`

**Evidence:** the `rules` of the needed job against the pipeline that failed to create.
**Common cause:** `rules` (or `only`, `except`) removed the needed job.
**Fix:** `optional: true` on the `needs` entry, or give both jobs the same rules. **Validation:** CI Lint simulation. **Prevention:** keep `rules` identical on jobs joined by `needs`.

### Problem 4: a job stays pending

**Evidence:** the job's `tags`; the runners available to the project; whether the job has a `resource_group`.
**Common causes:** a runner must hold every tag the job lists, and none does; another job holds the `resource_group`.
**What GitLab does:** it drops a pending job after 1 hour with no matching runner (`stuck_pending_no_matching_runners`) and after 24 hours with matching runners (`stuck_pending_with_matching_runners`).
**Fix:** correct the job's `tags` in the file. Changing a runner's tags or assigning a runner is a settings change for the runner's owner. **Rollback:** revert the commit.

### Problem 5: the cache never hits

**Evidence:** `cache:key` and `cache:paths` in the writing and reading jobs; which runner ran each; whether one ref is protected.
**Common causes:** several runners with no distributed cache; one `key` used for different `paths`; the writing and reading pipelines get different key suffixes (a protected and an unprotected ref, or an unprotected branch run once by a Developer and once by a Maintainer); the runner's disk or cache bucket is full.
**Fix:** one key per set of paths; `cache:fallback_keys`; a runner setup that shares the cache. Clear a bad cache by changing `cache:key`.
**Prevention:** jobs must work with an empty cache.

### Problem 6: `This GitLab CI configuration is invalid` or `config contains unknown keys`

**Evidence:** the full message from the pipeline editor or CI Lint, which names the job and keyword.
**Common causes:** a misspelled keyword (`imag` for `image`); wrong spacing or indentation.
**Fix:** correct the line CI Lint names. **Prevention:** edit in the pipeline editor, which verifies configuration syntax automatically.

## Not covered in this draft

- Runner installation, executors and autoscaling; parent-child and multi-project pipelines; merge trains.
- The `secrets` keyword with external providers, GitLab Secrets Manager, and `id_tokens:target_audience`.
- The job script for exchanging an ID token: use GitLab's provider pages.
- Security scanning templates, writing and publishing CI/CD components, `spec:inputs`.
- API calls that change project settings.

## Further reading

- [CI/CD YAML syntax reference](https://docs.gitlab.com/ci/yaml/)
- [Specify when jobs run with `rules`](https://docs.gitlab.com/ci/jobs/job_rules/) and [`workflow`](https://docs.gitlab.com/ci/yaml/workflow/)
- [Make jobs start earlier with `needs`](https://docs.gitlab.com/ci/yaml/needs/)
- [Caching in GitLab CI/CD](https://docs.gitlab.com/ci/caching/)
- [OpenID Connect ID token authentication](https://docs.gitlab.com/ci/secrets/id_token_authentication/) and [Connect to cloud services](https://docs.gitlab.com/ci/cloud_services/) (AWS, Azure, Google Cloud)
- [CI/CD variables](https://docs.gitlab.com/ci/variables/) and [predefined variables](https://docs.gitlab.com/ci/variables/predefined_variables/)
- [CI/CD job token](https://docs.gitlab.com/ci/jobs/ci_job_token/)
- [CI/CD components](https://docs.gitlab.com/ci/components/)
- [Validate GitLab CI/CD configuration](https://docs.gitlab.com/ci/yaml/lint/) and [CI Lint API](https://docs.gitlab.com/api/lint/)
- [Merge request pipelines](https://docs.gitlab.com/ci/pipelines/merge_request_pipelines/) and [Debugging CI/CD pipelines](https://docs.gitlab.com/ci/debugging/)
- [Migrate from GitHub Actions](https://docs.gitlab.com/ci/migration/github_actions/)
- Related handbook commands: `/platform-cicd:github-actions`, `/platform-security:secrets`, `/platform-security:supply-chain` and `/platform-skills:kingfisher` (a command of the full platform-skills plugin; skip this step if that plugin is not installed)
