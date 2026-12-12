# Security Policy

## Supported Versions

Platform Skills is a handbook that coding agents read, installed as a Claude Code plugin or as Agent Skills for GitHub Copilot, Cursor and Codex. Most of it is Markdown, and it also ships code that runs:

- Example configurations and scripts under `examples/`. You copy and run them, and some skills run them for you.
- `install.sh` and `scripts/render-skills.sh`, which write the skills into your project.
- `platform-guardrails`, an optional Claude Code plugin. Its hook scripts run in your sessions once you enable it.

Security fixes go into the latest 2.x release. 1.x is no longer supported.

| Version | Supported |
|---------|-----------|
| Latest 2.x | ✅ |
| 1.x and older | ❌ |

## Reporting a Vulnerability

**Do not open a public GitHub issue for security vulnerabilities.**

Report security issues privately via [GitHub Security Advisories](https://github.com/nitinjain999/platform-skills/security/advisories/new).

Include in your report:
- Description of the vulnerability
- File(s) and section(s) affected
- Potential impact (e.g. a code example that produces an insecure configuration)
- Suggested fix if you have one

You will receive a response within **7 days**. If the issue is confirmed, a fix will be released as a patch and credited to you in the changelog (unless you prefer to remain anonymous).

## Scope

Security reports are relevant for:
- Example configurations that produce insecure infrastructure (overly permissive IAM, exposed secrets, missing encryption)
- Shell script examples with command injection or unsafe variable expansion
- The hook scripts in the `platform-guardrails` plugin, `install.sh` and the scripts under `scripts/`
- GitHub Actions workflow examples with missing permission scoping or unpinned actions
- Reference guides that give actively harmful security advice

Out of scope:
- Theoretical risks with no realistic exploit path
- Issues in third-party tools referenced by this skill (report those upstream)
- The Claude Code platform itself (report via [Anthropic's responsible disclosure](https://www.anthropic.com/security))

## Security Philosophy

Platform Skills defaults to the most secure posture:
- Least-privilege IAM by default
- Pinned action SHAs over floating tags
- No secrets in examples — environment variables or secret managers only
- Explicit over implicit permissions

If you spot a pattern that contradicts this, please report it.
