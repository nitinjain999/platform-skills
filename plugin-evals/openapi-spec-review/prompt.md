---
description: "New (2.0.0): an OpenAPI 3.1 spec with a missing operationId, no security scheme and an inline error response, reviewed on a machine without the lint CLI."
tags: [document]
max_turns: 12
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
---

This spec goes to our partners next week. Review `openapi.yaml` and bring it up to a standard we can publish: every operation identifiable by client generators, authentication declared, and error responses defined once rather than inline. Running `redocly --version` on my machine prints `command not found`.

`openapi.yaml` (line numbers added):

```yaml
 1  openapi: "3.1.0"
 2  info:
 3    title: Orders API
 4    version: "1.4.0"
 5  paths:
 6    /orders:
 7      get:
 8        operationId: listOrders
 9        summary: List orders
10        responses:
11          "200":
12            description: A page of orders
13            content:
14              application/json:
15                schema:
16                  type: array
17                  items:
18                    $ref: "#/components/schemas/Order"
19    /orders/{orderId}:
20      get:
21        summary: Get one order
22        parameters:
23          - name: orderId
24            in: path
25            required: true
26            schema:
27              type: string
28        responses:
29          "200":
30            description: The order
31            content:
32              application/json:
33                schema:
34                  $ref: "#/components/schemas/Order"
35          "404":
36            description: Order not found
37  components:
38    schemas:
39      Order:
40        type: object
41        required: [id, status]
42        properties:
43          id:
44            type: string
45          status:
46            type: string
47            enum: [pending, paid, shipped]
```

1. List each gap, with the path and line number where it is.
2. Show the corrected spec in full.
3. Tell me exactly how to validate the result.
