---
title: MCP
custom_edit_url: null
---

# MCP (Model Context Protocol) Reference

## AWS Multi-Account Profiles

For managing AWS MCP servers across multiple accounts (SSO, Granted, assumed-role chains, credential_process, team sharing):

→ See `references/aws-mcp-profiles.md`

Command: `/platform-skills:mcp configure-aws`. The aws-profile command, which discovers, switches and checks the profiles themselves, is in the full platform-skills plugin from the project's marketplace.

---

## Protocol Fundamentals

MCP is a JSON-RPC 2.0 protocol that connects AI hosts (Claude Desktop, Claude Code) with servers exposing tools, resources, and prompts.

### Message Lifecycle

```
Host (client)                    MCP Server
     │                                │
     │──── initialize ───────────────>│  negotiate capabilities
     │<─── initialized ───────────────│
     │                                │
     │──── tools/list ───────────────>│  discover tools
     │<─── { tools: [...] } ──────────│
     │                                │
     │──── tools/call ───────────────>│  invoke tool
     │<─── { content: [...] } ────────│
     │                                │
     │──── resources/list ───────────>│  discover resources
     │<─── { resources: [...] } ──────│
     │                                │
     │──── resources/read ───────────>│  read resource
     │<─── { contents: [...] } ───────│
```

### Transport Options

| Transport | Use Case | Notes |
|-----------|----------|-------|
| `stdio` | Local CLI tools, Claude Desktop | Process-level isolation, simplest |
| Streamable HTTP | Remote servers, production APIs | The standard HTTP transport; needs an auth layer |
| HTTP+SSE | Clients that have not moved yet | Superseded by Streamable HTTP in the 2025-03-26 protocol revision; do not build new servers on it |

---

## TypeScript SDK

### Scaffold

The `@modelcontextprotocol/create-server` scaffolding package is deprecated on npm. Start from the SDK instead: the [MCP TypeScript SDK documentation](https://ts.sdk.modelcontextprotocol.io/) shows how to add it to a project. Pin the version in `package.json` and commit the lockfile.

### Tool Registration with Zod

```typescript
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";

const server = new McpServer({ name: "my-server", version: "1.0.0" });

server.tool(
  "search_docs",
  "Search internal documentation by keyword",
  {
    query: z.string().min(1).describe("Search query"),
    limit: z.number().int().min(1).max(50).default(10),
  },
  async ({ query, limit }) => {
    const results = await searchIndex(query, limit);
    return {
      content: [{ type: "text", text: JSON.stringify(results) }],
    };
  }
);
```

### Resource Provider

```typescript
server.resource(
  "config://app",
  "Application configuration",
  async (uri) => ({
    contents: [{
      uri: uri.href,
      text: JSON.stringify(getConfig()),
      mimeType: "application/json",
    }],
  })
);

// Parameterised resource template
server.resource(
  "user://{userId}/profile",
  "User profile by ID",
  async (uri, { userId }) => ({
    contents: [{
      uri: uri.href,
      text: JSON.stringify(await getUserProfile(userId)),
      mimeType: "application/json",
    }],
  })
);
```

### Prompt Template

```typescript
server.prompt(
  "summarise_pr",
  "Summarise a pull request for a code review",
  {
    pr_url: z.string().url(),
    style: z.enum(["brief", "detailed"]).default("brief"),
  },
  async ({ pr_url, style }) => ({
    messages: [{
      role: "user",
      content: {
        type: "text",
        text: `Summarise this PR in ${style} style: ${pr_url}`,
      },
    }],
  })
);
```

### stdio Transport

```typescript
const transport = new StdioServerTransport();
await server.connect(transport);
```

### Streamable HTTP Transport (remote)

Streamable HTTP is the specification's standard transport for a remote server: each message is an HTTP POST to one MCP endpoint, and the reply is a JSON object or an SSE stream scoped to that request. The older HTTP+SSE transport (a long-lived SSE stream plus a separate POST endpoint) was superseded in the 2025-03-26 protocol revision; keep it only for clients that have not moved.

This section uses the SDK 2.x packages `@modelcontextprotocol/server`, `@modelcontextprotocol/express` and `@modelcontextprotocol/node`, with `express`. The sections above still show the 1.x `@modelcontextprotocol/sdk` imports; the [upgrade guide](https://ts.sdk.modelcontextprotocol.io/v2/migration/upgrade-to-v2) lists what changes. Verified against typescript-sdk v2.5.0, [Serve with Express](https://github.com/modelcontextprotocol/typescript-sdk/blob/v2.5.0/docs/serving/express.md).

```typescript
import { createMcpExpressApp } from "@modelcontextprotocol/express";
import { toNodeHandler } from "@modelcontextprotocol/node";
import { createMcpHandler, McpServer } from "@modelcontextprotocol/server";
import * as z from "zod/v4";

// The factory runs once per request, so each call gets a fresh McpServer.
const handler = createMcpHandler(() => {
  const server = new McpServer({ name: "notes", version: "1.0.0" });
  server.registerTool(
    "add-note",
    { description: "Append a note", inputSchema: z.object({ text: z.string() }) },
    async ({ text }) => ({ content: [{ type: "text", text: `Saved: ${text}` }] })
  );
  return server;
});

// express() with express.json() already installed; the default 127.0.0.1 bind validates Host and Origin.
const app = createMcpExpressApp();
const node = toNodeHandler(handler);
app.all("/mcp", (req, res) => void node(req, res, req.body));

app.listen(3000);
```

- Binding to all interfaces drops the default host check, so name the hosts you serve: `createMcpExpressApp({ host: "0.0.0.0", allowedHosts: ["api.example.com"] })`.
- For bearer tokens, `requireBearerAuth` from `@modelcontextprotocol/express` goes in front of the route as middleware and takes your token verifier. The SDK's [Authorization guide](https://github.com/modelcontextprotocol/typescript-sdk/blob/v2.5.0/docs/serving/authorization.md) covers writing one.

**Validation** (with the server running locally):

```bash
curl -s -X POST http://127.0.0.1:3000/mcp \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
# Expected: one SSE "message" event whose data carries the tools/list result, including add-note
```

---

## Python SDK (FastMCP)

### Scaffold

The SDK is the `mcp` package on PyPI. Add it as the [MCP Python SDK installation guide](https://github.com/modelcontextprotocol/python-sdk#installation) describes, with the version pinned in your project's dependency file.

### Tool with Pydantic Validation

```python
import json

from mcp.server.fastmcp import FastMCP
from pydantic import BaseModel, Field

mcp = FastMCP("my-server")


class SearchInput(BaseModel):
    query: str = Field(description="Search query string")
    limit: int = Field(default=10, ge=1, le=50, description="Maximum results")


@mcp.tool()
async def search_docs(input: SearchInput) -> str:
    """Search internal documentation by keyword."""
    results = await search_index(input.query, input.limit)
    return json.dumps(results)
```

### Resource

```python
@mcp.resource("config://app")
async def app_config() -> str:
    """Expose application configuration."""
    return json.dumps(get_config())

@mcp.resource("user://{user_id}/profile")
async def user_profile(user_id: str) -> str:
    """User profile by ID."""
    return json.dumps(await get_user_profile(user_id))
```

### Run

```python
if __name__ == "__main__":
    mcp.run()        # stdio (default)
```

### Streamable HTTP (SDK 2.x)

To serve on a port instead of stdio, name the transport in `run()`:

```python
from mcp.server import MCPServer

mcp = MCPServer("bookshop")


@mcp.tool()
def search_books(query: str) -> str:
    """Search the catalog by title or author."""
    return f"Found 3 books matching {query!r}."


if __name__ == "__main__":
    mcp.run(transport="streamable-http", port=3001)
```

Clients connect to `http://127.0.0.1:3001/mcp`. Transport options go to `run()`, not to the constructor:

- `host` and `port`: where to listen. Defaults `127.0.0.1` and `8000`.
- `streamable_http_path`: where the MCP endpoint lives. Default `/mcp`.
- `json_response=True`: answer each POST with a single JSON body instead of an SSE stream.
- `stateless_http=True`: a fresh transport per request, no session tracking.

On SDK 2.x `FastMCP` is renamed `MCPServer`, and `from mcp.server.fastmcp import FastMCP` fails with `ModuleNotFoundError`; the examples above this subsection still use the 1.x name. `mcp.run(transport="sse")` still works for clients that have not moved, but do not build a new server on it. Verified against python-sdk v2.3.0: [Running your server](https://github.com/modelcontextprotocol/python-sdk/blob/v2.3.0/docs/run/index.md) and the [migration guide](https://github.com/modelcontextprotocol/python-sdk/blob/v2.3.0/docs/migration.md).

---

## Schema Design

### Zod Best Practices (TypeScript)

```typescript
// Good — narrow, descriptive schemas
const InputSchema = z.object({
  environment: z.enum(["dev", "staging", "prod"]),
  timeout_ms: z.number().int().min(100).max(30_000).default(5_000),
  tags: z.array(z.string().max(64)).max(20).optional(),
});

// Bad — overly permissive
const BadSchema = z.object({
  data: z.any(),        // ❌ no validation
  config: z.object({}), // ❌ empty object
});
```

### Pydantic Best Practices (Python)

```python
from pydantic import BaseModel, Field, validator

class SearchInput(BaseModel):
    query: str = Field(..., min_length=1, max_length=500)
    limit: int = Field(10, ge=1, le=50)
    filters: list[str] = Field(default_factory=list)

    @validator("filters")
    def no_empty_filters(cls, v):
        return [f.strip() for f in v if f.strip()]
```

---

## Error Handling

```typescript
// TypeScript — return structured errors, never throw to client
server.tool("risky_op", "...", { id: z.string() }, async ({ id }) => {
  try {
    const result = await performOperation(id);
    return { content: [{ type: "text", text: JSON.stringify(result) }] };
  } catch (err) {
    return {
      content: [{ type: "text", text: `Error: ${err.message}` }],
      isError: true,
    };
  }
});
```

```python
# Python — return error content, never let exceptions propagate unhandled
@mcp.tool()
async def risky_op(id: str) -> str:
    try:
        return json.dumps(await perform_operation(id))
    except OperationError as e:
        return f"Error: {e}"
```

---

## Testing and Debugging

### MCP Inspector

Test the server with the MCP Inspector in your own terminal; the skill does not run it. Modes and flags are in the [MCP Inspector documentation](https://modelcontextprotocol.io/docs/tools/inspector).

[//]: # (full-plugin-only)

The skill prints this command and does not run it. The version is pinned so that `npx` fetches a known release, not whatever was published last.

```bash
# Launch interactive protocol debugger
npx @modelcontextprotocol/inspector@2.19.0 node dist/index.js
```

[//]: # (/full-plugin-only)

Verify:
- Tools appear in the tool list
- Schemas reject invalid inputs with clear messages
- Successful calls return well-formed `content` arrays
- Error calls set `isError: true`

### Protocol Smoke Test (curl)

```bash
# List tools via stdio
echo '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}' \
  | node dist/index.js
```

---

## Security

### Authentication (HTTP transport)

```typescript
app.use((req, res, next) => {
  const token = req.headers.authorization?.split(" ")[1];
  if (!verifyToken(token)) return res.status(401).json({ error: "Unauthorized" });
  next();
});
```

### Rate Limiting

```typescript
import rateLimit from "express-rate-limit";

app.use("/mcp", rateLimit({
  windowMs: 60 * 1000,
  max: 100,
  message: { error: "Too many requests" },
}));
```

### Secrets — Never in Tool Responses

```typescript
// ❌ Never expose credentials in tool output
return { content: [{ type: "text", text: JSON.stringify({ apiKey: upstreamClient.apiKey }) }] };

// ✅ Return only what the client needs
return { content: [{ type: "text", text: JSON.stringify({ status: "authenticated" }) }] };
```

---

## Deployment Checklist

- [ ] All tool inputs validated with Zod or Pydantic schemas
- [ ] Error paths return `isError: true`, not unhandled exceptions
- [ ] No credentials or secrets in resource content or tool responses
- [ ] Authentication on HTTP transports
- [ ] Rate limiting configured
- [ ] Protocol compliance verified with MCP Inspector
- [ ] Secrets supplied at runtime (the host config's `env` block or a secret manager), never hard-coded in source or committed config
- [ ] Logging of tool calls (without sensitive param values)
