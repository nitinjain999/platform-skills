---
name: mcp
description: "Build, review and debug MCP (Model Context Protocol) servers and clients. Use when scaffolding an MCP server, a tool is missing in the host, JSON-RPC or schema errors appear, or you want AWS MCP server entries per profile. Not for switching AWS profiles: use aws-profile for that."
argument-hint: "[create|review|debug] [typescript|python] [description]"
title: "MCP Command"
sidebar_label: "mcp"
custom_edit_url: null
---

Build, review, or debug an MCP (Model Context Protocol) server or client.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Mode: create

Scaffold a production-ready MCP server.

Steps:
1. Ask for: language (TypeScript or Python), transport (stdio / Streamable HTTP), list of tools and resources needed
2. Generate project scaffold with correct SDK setup
3. Implement tool handlers with Zod (TypeScript) or Pydantic (Python) schema validation
4. Add resource providers and prompt templates as needed
5. Configure transport layer
6. Add error handling — return `isError: true` content, never throw unhandled exceptions to clients
7. Add authentication and rate limiting for HTTP transports
8. Say how to test with the MCP Inspector and what a healthy server shows
9. Add deployment checklist (env vars, secrets, logging)

**Validation:** before connecting a host, the user tests the server with the MCP Inspector ([MCP Inspector documentation](https://modelcontextprotocol.io/docs/tools/inspector)) and checks that the tools list and the resources list appear and that there are no startup errors. If the host does not discover the server, continue in this skill's debug mode.

[//]: # (full-plugin-only)

The command for the user's own terminal (print it, do not run it):
```bash
# Smoke-test the MCP server before connecting a host
# The version is pinned: an unpinned npx runs whatever was published last
npx @modelcontextprotocol/inspector@2.19.0 <your-server-command>
# This opens an interactive inspector — verify: tools list, resources list, no startup errors
# If the server is not discovered by the host, run /platform-skills:mcp debug
```

[//]: # (/full-plugin-only)

Reference: `references/mcp.md` → Protocol Fundamentals, TypeScript SDK, Python SDK

## Mode: review

Review an existing MCP server or client implementation.

Evaluate in priority order:
1. **Protocol compliance** — JSON-RPC 2.0 correctness, proper capability negotiation, well-formed content arrays
2. **Schema validation** — all tool inputs validated with Zod/Pydantic; no `z.any()` or empty schemas
3. **Security** — no credentials in tool responses or resource content; auth on HTTP transports; rate limiting present
4. **Error handling** — errors return `isError: true` with a message, not unhandled exceptions
5. **Transport** — correct transport for the use case; no blocking sync code in async transports; a new remote server on HTTP+SSE is a finding, because Streamable HTTP superseded it in the 2025-03-26 protocol revision (`references/mcp.md` → Streamable HTTP Transport)

Output: Critical (must fix) / Improvement (should fix) / Note (informational)

Reference: `references/mcp.md` → Security, Error Handling, Testing and Debugging

## Mode: debug

Diagnose MCP protocol or integration failures.

Classify the failure:
- **Transport** — connection refused, EOF, serialisation error
- **Protocol** — malformed JSON-RPC, missing `id`, wrong method names
- **Schema** — Zod/Pydantic validation rejection, unexpected input types
- **Handler** — unhandled exception, timeout, wrong return shape
- **Integration** — tool not appearing in host, capabilities mismatch

Evidence to collect. The MCP Inspector verifies protocol compliance: ask the user to test the server with it and to report what it shows ([MCP Inspector documentation](https://modelcontextprotocol.io/docs/tools/inspector)).

[//]: # (full-plugin-only)

It is a step for the user's own terminal: print the command, do not run it.
```bash
# Pinned: an unpinned npx runs whatever was published last
npx @modelcontextprotocol/inspector@2.19.0 node dist/index.js
```

[//]: # (/full-plugin-only)

Then:
```bash
# Smoke-test via stdio
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}' | node dist/index.js

# Check for schema errors
node -e "require('./dist/index.js')" 2>&1
```

Provide: observed symptom → likely root cause → evidence command → fix → validation step

### Corner cases

| What you see | Why | How to check | What to do |
|---|---|---|---|
| `ModuleNotFoundError: No module named 'mcp.server.fastmcp'` | Python SDK 2.x renamed `FastMCP` to `MCPServer` | `mcp version` prints the installed SDK version | Import `MCPServer` from `mcp.server`, or stay on a pinned 1.x release until you migrate |
| `TypeError: MCPServer.__init__() got an unexpected keyword argument 'port'` | On 2.x the transport options belong to `run()`, not to the constructor | Look for `host=` or `port=` in the `MCPServer(...)` call | Move them: `mcp.run(transport="streamable-http", port=3001)` |
| A TypeScript HTTP server stops checking the `Host` header once it listens on `0.0.0.0` | `createMcpExpressApp` validates `Host` and `Origin` for the default `127.0.0.1` bind; binding to all interfaces drops that default | The options passed to `createMcpExpressApp` | Name the hosts: `createMcpExpressApp({ host: "0.0.0.0", allowedHosts: ["api.example.com"] })` |
| A server in `.mcp.json` never shows up in Claude Code | Project-scoped servers need the user's approval, and the earlier choice is kept | `claude mcp list` in the user's terminal | The user runs `claude mcp reset-project-choices` and approves the server |
| A headless run starts a server nobody approved | In `claude -p` runs Claude Code cannot show the approval prompt and loads project-scoped servers without asking | Read `.mcp.json` before a headless run in a repository you do not own | Review or remove entries you do not trust first |
| `claude mcp add --env KEY=value my-server ...` is rejected | `--env` takes several `KEY=value` pairs, so a server name right after it is read as another pair | The order of the options | Put another option between them, such as `--transport stdio` |

Sources: python-sdk v2.3.0 ([Running your server](https://github.com/modelcontextprotocol/python-sdk/blob/v2.3.0/docs/run/index.md), [migration guide](https://github.com/modelcontextprotocol/python-sdk/blob/v2.3.0/docs/migration.md)), typescript-sdk v2.5.0 ([Serve with Express](https://github.com/modelcontextprotocol/typescript-sdk/blob/v2.5.0/docs/serving/express.md)) and the [Claude Code MCP documentation](https://code.claude.com/docs/en/mcp).

## Mode: configure-aws

Generate credential_process-backed MCP server configs for AWS services, with upfront cost warnings and CLI-first alternatives. A config names a server program the user has already installed by following AWS's own instructions ([installation guide](https://awslabs.github.io/mcp/installation)); this skill installs no server, starts none and prints the config for the user to place.

```
/platform-skills:mcp configure-aws [service|kit] [--profile <profile>] [--region <region>] [--host vscode|claude|both] [--multi-account]
```

**Examples:**
```
/platform-skills:mcp configure-aws eks-debug --profile prod-platform-eu --region eu-west-1 --host both
/platform-skills:mcp configure-aws eks --profile dev-sandbox --host vscode
/platform-skills:mcp configure-aws knowledge --host claude
/platform-skills:mcp configure-aws eks --profile prod-eu --region eu-west-1 --multi-account
```

[//]: # (full-plugin-only)

The config can instead start the server through `uvx` with a pinned package version, which the MCP client fetches and starts itself; Step 4 shows both forms. For VS Code the command also takes `--scope global|workspace` (Question 6).

[//]: # (/full-plugin-only)

### Step 0: Gather Inputs (interactive — fires when any required value is missing)

When the user invokes `configure-aws` without arguments, or omits any required value, prompt for each missing piece **one question at a time** before proceeding.

**Question 1 — Service or kit** (skip if already provided as positional arg):
```
Which AWS service or starter kit do you need?

Services:
  eks         EKS cluster ops, nodegroups           (~2,000 tokens)
  cloudwatch  Logs, metrics, alarms                 (~1,750 tokens)
  prometheus  AMP metrics, rule groups              (~1,000 tokens)
  iam         IAM queries, read-only                (~1,500 tokens)
  bedrock-kb  Knowledge base retrieve + generate    (~750 tokens)
  docs        Real-time AWS documentation           (~500 tokens)
  api         All AWS services, catch-all           (~2,500 tokens)
  billing     Cost Explorer, budgets                (~1,000 tokens)
  serverless  SAM, Lambda lifecycle                 (~1,250 tokens)
  dynamodb    Table ops, queries                    (~1,250 tokens)

Starter kits (pre-bundled):
  eks-debug   eks + cloudwatch                      (~3,750 tokens)
  observe     cloudwatch + prometheus               (~2,750 tokens)
  knowledge   docs + bedrock-kb                     (~1,250 tokens)
  deploy      api + serverless                      (~3,750 tokens)
  cost        billing                               (~1,000 tokens)

Enter service or kit name:
```

**Question 2 — Host** (skip if `--host` provided):
```
Which tool are you configuring for?
  1. VS Code
  2. Claude Code
  3. Both

Enter 1, 2, or 3:
```

**Question 3 — AWS profile** (skip if `--profile` provided):

Ask for the profile name. Don't open the user's AWS config file or any other AWS file to list profiles: if the user doesn't know the name, `aws configure list-profiles` in their own terminal prints the names. If the user has not said which environment the profile belongs to (prod, staging, dev), ask; do not look it up in a file.
```
Which AWS profile should MCP servers use?
(`aws configure list-profiles` in your terminal lists the names)

Enter profile name (or press enter for no profile — uses ambient credentials):
```

**Question 4 — Region** (skip if `--region` provided):

Ask for the region; don't read it from the user's AWS config file:
```
AWS region? (e.g. eu-west-1):
```

**Question 5 — Multi-account** (`eks` service only; skip if `--multi-account` provided or service is not eks):
```
Generate one named instance per production profile? (multi-account mode)
  This creates eks-prod-eu, eks-prod-us, etc.
  If yes, list the profile names to include, with the region of each.

[y/N]:
```

[//]: # (full-plugin-only)

**Question 6 — Scope** (VS Code only; skip if `--scope` provided):
```
VS Code config scope?
  1. Workspace — .vscode/mcp.json (this project only)
  2. Global    — user-profile mcp.json, all VS Code windows

Enter 1 or 2:
```

[//]: # (/full-plugin-only)

After collecting all answers, confirm before proceeding:
```
Summary:
  Service/kit : eks-debug (eks + cloudwatch)
  Host        : both (VS Code + Claude Code)
  Profile     : prod-platform-eu
  Region      : eu-west-1
  VS Code scope: workspace

Proceeding with cost check...
```

Then continue with Steps 1–4 below using the collected values.

---

### Step 1: Cost Warning

Before generating any config, show tool count and token cost. If total exceeds 5,000 tokens, flag it:

```
Servers requested: eks-mcp-server + cloudwatch-mcp-server

  awslabs.eks-mcp-server           ~40 tools   ~2,000 tokens
  awslabs.cloudwatch-mcp-server    ~35 tools   ~1,750 tokens
  ──────────────────────────────────────────────────────────
  Total                            ~75 tools   ~3,750 tokens

✓ Within recommended budget (<5,000 tokens). Continue? [y/N]
```

If over 5,000 tokens:
```
⚠ Over budget — ~8,500 tokens will be consumed by tool definitions before any conversation.
  This will noticeably compress available context for reasoning.
  Recommended: split into separate sessions, one kit per task.
  Continue anyway? [y/N]
```

### Step 2: CLI-First Check

For simple single-service requests, show the CLI alternative before generating MCP config:

```
💡 For common EKS queries, the AWS CLI costs zero context:

  aws eks list-clusters --profile prod-platform-eu --region eu-west-1
  aws eks describe-cluster --name my-cluster --profile prod-platform-eu --region eu-west-1
  aws eks list-nodegroups --cluster-name my-cluster --profile prod-platform-eu

MCP adds value when the AI needs to chain calls — e.g., list clusters → describe all nodegroups →
correlate with CloudWatch alarms → identify degraded nodes → suggest remediation.

Is that the task you need? [y to continue with MCP / n to use CLI]
```

### Step 3: credential_process Check

Before generating the config, ask whether the target profile already has `credential_process` configured (don't open the user's AWS config file to check):

- **Yes** → generate config with `AWS_PROFILE` env var (credential_process handles refresh)
- **No, or not sure** → warn and emit both the MCP config AND the recommended profile stanza for the user's AWS config file:

```
⚠ Without credential_process, MCP servers using profile 'prod-platform-eu'
  will fail silently when the SSO token expires (TTL: ~8h).

  Add this to the profile in your AWS config file for automatic credential refresh:

  [profile prod-platform-eu]
  # ... existing fields ...
  credential_process = granted credential-process --profile prod-platform-eu

  See: references/aws-mcp-profiles.md → credential_process Pattern
```

### Step 4: Config Generation

Print the JSON for the target host(s); the user places it in the file, the skill does not write it. Always set both `AWS_PROFILE` and `AWS_REGION`. Always include an `_account` comment, filled from what the user told you (account, environment, permission set).

`command` is the name or path of the server program the user has already installed by following AWS's own instructions ([installation guide](https://awslabs.github.io/mcp/installation)). Ask the user for it; do not guess it, and do not install or start anything. Add the arguments that server's own documentation lists.

```json
{
  "mcpServers": {
    "eks-prod-eu": {
      "command": "YOUR_INSTALLED_SERVER_COMMAND",
      "env": {
        "AWS_PROFILE": "prod-platform-eu",
        "AWS_REGION": "eu-west-1"
      },
      "_account": "Account: 123456789 | Env: prod | Permission: PowerUser"
    }
  }
}
```

- **Claude Code:** the user places this in `.mcp.json` in the repository root (project scope), reviews it and commits it; Claude Code asks them to approve a project-scoped server before using it. Do not edit a user-level file: a server for all projects is the user's own `claude mcp add --scope user` step in their terminal.
- **VS Code:** the user places the server entry in the workspace `.vscode/mcp.json` under the top-level `servers` key, not `mcpServers` ([VS Code MCP configuration reference](https://code.visualstudio.com/docs/agents/reference/mcp-configuration)). For all workspaces, the user opens the user-profile `mcp.json` with **MCP: Open User Configuration**, or adds the server with `code --add-mcp`.

[//]: # (full-plugin-only)

The config can instead start the server through `uvx`, which the MCP client runs itself. Always version-pin.

**VS Code (`.vscode/mcp.json`, top-level `servers` key):**
```json
{
  "servers": {
    "eks-prod-eu": {
      "command": "uvx",
      "args": ["awslabs.eks-mcp-server==VERSION", "--region", "eu-west-1"],
      "env": {
        "AWS_PROFILE": "prod-platform-eu",
        "AWS_REGION": "eu-west-1"
      },
      "_account": "Account: 123456789 | Env: prod | Permission: PowerUser"
    },
    "cloudwatch-prod-eu": {
      "command": "uvx",
      "args": ["awslabs.cloudwatch-mcp-server==VERSION"],
      "env": {
        "AWS_PROFILE": "prod-platform-eu",
        "AWS_REGION": "eu-west-1"
      },
      "_account": "Account: 123456789 | Env: prod | Permission: PowerUser"
    }
  }
}
```

**Claude Code (`.mcp.json` in the repository root, project scope):** print this JSON for the user to place, review and commit; Claude Code asks them to approve a project-scoped server before using it. Do not edit user-level files: Claude Code keeps local- and user-scoped servers in `~/.claude.json`, and adding one there is the user's own `claude mcp add --scope user` step in their terminal.
```json
{
  "mcpServers": {
    "eks-prod-eu": {
      "command": "uvx",
      "args": ["awslabs.eks-mcp-server==VERSION", "--region", "eu-west-1"],
      "env": {
        "AWS_PROFILE": "prod-platform-eu",
        "AWS_REGION": "eu-west-1"
      },
      "_account": "Account: 123456789 | Env: prod | Permission: PowerUser"
    }
  }
}
```

Replace `VERSION` with the current version from PyPI:
```bash
pip index versions awslabs.eks-mcp-server 2>/dev/null | head -1
```

[//]: # (/full-plugin-only)

### Multi-Account Mode (`--multi-account`)

When `--multi-account` is passed for the `eks` service, generate a distinct named instance for each production profile the user listed, with the region they gave for it. Ask for the names and regions; do not read them from a file in the home directory. Each instance is the Step 4 entry under its own name (`eks-prod-eu`, `eks-prod-us`) with its own `AWS_PROFILE` and `AWS_REGION`.

[//]: # (full-plugin-only)

```json
{
  "mcpServers": {
    "eks-prod-eu": {
      "command": "uvx",
      "args": ["awslabs.eks-mcp-server==VERSION", "--region", "eu-west-1"],
      "env": { "AWS_PROFILE": "prod-platform-eu", "AWS_REGION": "eu-west-1" },
      "_account": "123456789 | prod-eu"
    },
    "eks-prod-us": {
      "command": "uvx",
      "args": ["awslabs.eks-mcp-server==VERSION", "--region", "us-east-1"],
      "env": { "AWS_PROFILE": "prod-platform-us", "AWS_REGION": "us-east-1" },
      "_account": "234567890 | prod-us"
    }
  }
}
```

[//]: # (/full-plugin-only)

Show updated token cost after generating multi-instance config.

### AWS MCP Server Catalog

| Kit / Service | Package | ~Tokens | Use case |
|--------------|---------|---------|---------|
| `eks` | `awslabs.eks-mcp-server` | ~2,000 | Cluster ops, nodegroups |
| `cloudwatch` | `awslabs.cloudwatch-mcp-server` | ~1,750 | Logs, metrics, alarms |
| `prometheus` | `awslabs.prometheus-mcp-server` | ~1,000 | AMP metrics, rule groups |
| `iam` | `awslabs.iam-mcp-server` | ~1,500 | IAM queries (read-only) |
| `bedrock-kb` | `awslabs.bedrock-kb-retrieval-mcp-server` | ~750 | KB retrieve + generate |
| `docs` | `awslabs.aws-documentation-mcp-server` | ~500 | Real-time AWS docs |
| `api` | `awslabs.aws-api-mcp-server` | ~2,500 | All AWS services (catch-all) |
| `billing` | `awslabs.billing-cost-management-mcp-server` | ~1,000 | Cost Explorer, budgets |
| `serverless` | `awslabs.aws-serverless-mcp-server` | ~1,250 | SAM, Lambda lifecycle |
| `dynamodb` | `awslabs.dynamodb-mcp-server` | ~1,250 | Table ops, queries |

**Starter kits** (give a kit name instead of a service name):

| Kit | Servers | ~Tokens |
|-----|---------|---------|
| `eks-debug` | eks + cloudwatch | ~3,750 |
| `observe` | cloudwatch + prometheus | ~2,750 |
| `knowledge` | docs + bedrock-kb | ~1,250 |
| `deploy` | api + serverless | ~3,750 |
| `cost` | billing | ~1,000 |

Reference: `references/aws-mcp-profiles.md`
