# Privacy policy

Last updated: 2026-12-12

This policy covers every plugin published from this repository: `platform-skills`, `platform-guardrails` and the six directory plugins (`platform-kubernetes`, `platform-gitops`, `platform-security`, `platform-cicd`, `platform-cloud-ops` and `platform-devex`). It also covers the GitHub Copilot, Cursor and Codex installs.

## What the plugins collect

Nothing. The plugins are instructions that your AI agent reads: skills, reference guides and examples. They have no telemetry, no analytics and no MCP server. They send nothing to this project or its maintainer.

## What runs on your machine

- **The six directory plugins** hold Markdown only. They ship no scripts and no hooks. They don't post to GitHub or upload scan results on your behalf: the PR triage, PR review and preflight skills draft replies, reviews and reports for you to post, and the Trivy and Checkov scans write their results to a local file.
- **`platform-skills`** also ships examples and a few scripts. A script runs only as a step of a skill, on your machine, and none of them sends anything to this project. Some reach your own services when a step needs it, after you say yes:
  - the PR triage helper reads review comments and posts your replies to your pull request through `gh`;
  - with `--upload-sarif`, the Trivy image scan and the Checkov plan scan upload their results to your repository's code scanning through `gh`.
- **`platform-guardrails`** adds hooks that run on your machine. In a project that commits `.ai-governance.yaml`, one checks each tool call against that policy. The other keeps a learnings log in `~/.claude/.learnings` or in the project's `.learnings` folder. Both stay local.

## Commands that reach your own services

Skills ask your agent to run tools such as `kubectl`, `helm`, `flux`, `terraform`, `aws`, `az`, `gcloud` and `gh`. Those commands reach your own clusters, cloud accounts and repositories with your own credentials. A few tools reach their own vendor's service as part of their job:

- Infracost sends the resource types and sizes in your Terraform to its pricing API, to price them.
- Trivy downloads its vulnerability database.
- When you ask the Kingfisher skill to validate a leaked secret, Kingfisher sends that secret to the service that issued it, to check whether it still works.

Each tool's own terms apply. None of this traffic reaches this project.

## Your AI tool and GitHub

The agent that reads these plugins handles your prompts and files under its own provider's privacy policy. This applies to Claude Code, GitHub Copilot, Cursor and Codex alike. Issues, pull requests and discussions on this repository are public, and GitHub's privacy statement applies to them.

## Changes and contact

Changes to this policy appear in the repository history and in [CHANGELOG.md](CHANGELOG.md). Ask a question in a [GitHub issue](https://github.com/nitinjain999/platform-skills/issues). For a security concern, use [GitHub Security Advisories](SECURITY.md).
