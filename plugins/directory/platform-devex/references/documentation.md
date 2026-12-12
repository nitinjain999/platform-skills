# Code Documentation Reference

> Run a command from this guide that changes a cluster, a cloud account, a host, a repository, a pull request or an organization setting only after the user says yes to it, or print it for the user to run in their own terminal.

Covers inline docstrings, JSDoc, OpenAPI/Swagger specs, documentation sites, and developer guides.

---

## Python Docstrings

### Google Style (preferred for most projects)

```python
def fetch_user(user_id: int, active_only: bool = True) -> dict:
    """Fetch a single user record by ID.

    Args:
        user_id: Unique identifier for the user.
        active_only: When True, raise an error for inactive users.

    Returns:
        A dict containing user fields (id, name, email, created_at).

    Raises:
        ValueError: If user_id is not a positive integer.
        UserNotFoundError: If no matching user exists.

    Example:
        >>> fetch_user(42)
        {'id': 42, 'name': 'Alice', 'email': 'alice@example.com', ...}
    """
```

### NumPy Style (scientific/data projects)

```python
def compute_similarity(vec_a: np.ndarray, vec_b: np.ndarray) -> float:
    """Compute cosine similarity between two vectors.

    Parameters
    ----------
    vec_a : np.ndarray
        First input vector, shape (n,).
    vec_b : np.ndarray
        Second input vector, shape (n,).

    Returns
    -------
    float
        Cosine similarity in the range [-1, 1].

    Raises
    ------
    ValueError
        If vectors have different lengths.
    """
```

### Sphinx Style (legacy or Sphinx-based sites)

```python
def process_payment(order_id: str, amount: float) -> bool:
    """Process a payment for an order.

    :param order_id: The order identifier.
    :type order_id: str
    :param amount: Payment amount in USD.
    :type amount: float
    :returns: True if payment succeeded.
    :rtype: bool
    :raises PaymentError: If the payment gateway rejects the charge.
    """
```

### Validation

```bash
python -m doctest module.py            # run doctest examples
pytest --doctest-modules               # pytest integration
interrogate --fail-under=80 src/       # coverage check
```

---

## TypeScript / JavaScript JSDoc

### Function

```typescript
/**
 * Fetches a paginated list of products from the catalog.
 *
 * @param {string} categoryId - The category to filter by.
 * @param {number} [page=1] - Page number (1-indexed).
 * @param {number} [limit=20] - Maximum items per page.
 * @returns {Promise<ProductPage>} Resolves to a page of product records.
 * @throws {NotFoundError} If the category does not exist.
 *
 * @example
 * const page = await fetchProducts('electronics', 2, 10);
 * console.log(page.items[0].name);
 */
async function fetchProducts(
  categoryId: string,
  page = 1,
  limit = 20
): Promise<ProductPage> { ... }
```

### Class and Interface

```typescript
/**
 * Client for the orders API.
 *
 * @example
 * const client = new OrdersClient({ baseUrl: 'https://api.example.com' });
 * const order = await client.create({ productId: 'prod-1', quantity: 2 });
 */
class OrdersClient {
  /**
   * @param {OrdersClientOptions} options - Client configuration.
   */
  constructor(private options: OrdersClientOptions) {}

  /**
   * Create a new order.
   *
   * @param {CreateOrderInput} input - Order creation payload.
   * @returns {Promise<Order>} The created order.
   */
  async create(input: CreateOrderInput): Promise<Order> { ... }
}
```

### Validation

```bash
tsc --noEmit                           # type-check all JSDoc
typedoc --version                      # TypeDoc installed? If not, stop: https://typedoc.org/
typedoc --out docs src/                # generate HTML docs
```

---

## OpenAPI 3.1 Specification

### Complete Example

```yaml
openapi: "3.1.0"
info:
  title: Orders API
  version: "1.0.0"
  description: Manages customer orders and payment processing.

paths:
  /orders:
    post:
      summary: Create an order
      operationId: createOrder
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: "#/components/schemas/CreateOrderInput"
            example:
              productId: "prod-123"
              quantity: 2
      responses:
        "201":
          description: Order created
          content:
            application/json:
              schema:
                $ref: "#/components/schemas/Order"
        "400":
          $ref: "#/components/responses/ValidationError"
        "401":
          $ref: "#/components/responses/Unauthorized"

  /orders/{orderId}:
    get:
      summary: Get an order by ID
      operationId: getOrder
      parameters:
        - name: orderId
          in: path
          required: true
          schema:
            type: string
            format: uuid
      responses:
        "200":
          description: Order found
          content:
            application/json:
              schema:
                $ref: "#/components/schemas/Order"
        "404":
          $ref: "#/components/responses/NotFound"

components:
  schemas:
    CreateOrderInput:
      type: object
      required: [productId, quantity]
      properties:
        productId:
          type: string
          minLength: 1
        quantity:
          type: integer
          minimum: 1
          maximum: 100

    Order:
      type: object
      required: [id, productId, quantity, status, createdAt]
      properties:
        id:
          type: string
          format: uuid
        productId:
          type: string
        quantity:
          type: integer
        status:
          type: string
          enum: [pending, paid, shipped, cancelled]
        createdAt:
          type: string
          format: date-time

  responses:
    ValidationError:
      description: Request body failed validation
      content:
        application/json:
          schema:
            type: object
            properties:
              error:
                type: string
              details:
                type: array
                items:
                  type: string
    Unauthorized:
      description: Missing or invalid authentication token
    NotFound:
      description: Resource not found

  securitySchemes:
    bearerAuth:
      type: http
      scheme: bearer
      bearerFormat: JWT

security:
  - bearerAuth: []
```

### Validation

```bash
redocly --version                       # Redocly CLI installed? If not, stop: https://redocly.com/docs/cli/installation
redocly lint openapi.yaml
redocly build-docs openapi.yaml --output docs/api.html
```

### OpenAPI 3.2 additions

OpenAPI 3.2.0 (released 2025-09-19, release notes: https://github.com/OAI/OpenAPI-Specification/releases/tag/3.2.0) adds, among others: sequential media types with `itemSchema`, the `query` operation and `additionalOperations`, the `querystring` parameter location, `parent`, `kind` and `summary` on tags, the OAuth 2.0 `deviceAuthorization` flow, and `deprecated` on security schemes. Use it only when the API needs one of these and every consumer of the file reads 3.2. The current patch release is 3.2.1 (2026-09-10), which changes wording only.

A streamed response describes one item, not the whole body:

```yaml
openapi: "3.2.1"
info:
  title: Orders API
  version: "1.4.0"
paths:
  /orders/export:
    get:
      operationId: exportOrders
      summary: Stream every order as JSON Lines
      responses:
        "200":
          description: One order per line, sent until the export is complete
          content:
            application/jsonl:
              itemSchema:
                $ref: "#/components/schemas/Order"
components:
  schemas:
    Order:
      type: object
      required: [id, status]
      properties:
        id:
          type: string
        status:
          type: string
          enum: [pending, paid, shipped]
```

For `text/event-stream`, `itemSchema` describes one parsed event: an object with a required `data` string and optional `event`, `id` and `retry` (an integer, minimum 0).

```bash
redocly --version                       # Redocly CLI 2.x checks OpenAPI 3.2. If not installed, stop: https://redocly.com/docs/cli/installation
redocly lint openapi.yaml
```

---

## FastAPI Auto-Documentation

```python
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
from typing import Annotated

app = FastAPI(
    title="Orders API",
    version="1.0.0",
    description="Manages customer orders and payment processing.",
)

class CreateOrderInput(BaseModel):
    product_id: Annotated[str, Field(min_length=1, description="Product identifier")]
    quantity: Annotated[int, Field(ge=1, le=100, description="Units to order")]

class Order(BaseModel):
    id: str
    product_id: str
    quantity: int
    status: str

@app.post(
    "/orders",
    response_model=Order,
    status_code=201,
    summary="Create an order",
    responses={400: {"description": "Validation error"}},
)
async def create_order(body: CreateOrderInput) -> Order:
    """Create a new order.

    Returns the created order with an assigned ID and initial `pending` status.
    """
    return await order_service.create(body)
```

Access auto-generated docs at `/docs` (Swagger UI) and `/redoc`.

---

## NestJS Auto-Documentation (Swagger)

```typescript
import { ApiProperty, ApiOperation, ApiResponse } from "@nestjs/swagger";
import { IsString, IsInt, Min, Max } from "class-validator";

export class CreateOrderDto {
  @ApiProperty({ description: "Product identifier", minLength: 1 })
  @IsString()
  productId: string;

  @ApiProperty({ description: "Units to order", minimum: 1, maximum: 100 })
  @IsInt()
  @Min(1)
  @Max(100)
  quantity: number;
}

@Controller("orders")
export class OrdersController {
  @Post()
  @ApiOperation({ summary: "Create an order" })
  @ApiResponse({ status: 201, description: "Order created", type: OrderDto })
  @ApiResponse({ status: 400, description: "Validation error" })
  async create(@Body() dto: CreateOrderDto): Promise<OrderDto> { ... }
}
```

---

## Documentation Coverage

### Python — interrogate

```bash
# Install instructions: https://interrogate.readthedocs.io/en/latest/#installation
interrogate --fail-under=80 --ignore-init-method src/
```

### TypeScript

No coverage command is given for TypeScript: `typedoc-coverage`, which this section used to name, is not a published npm package. TypeDoc's own [`validation.notDocumented`](https://typedoc.org/documents/Options.Validation.html) option warns for each symbol that has no doc comment; otherwise report the documented and undocumented public symbols by count.

### Coverage Targets

| Project Type | Minimum Coverage |
|-------------|-----------------|
| Public library | 95% |
| Internal service | 80% |
| CLI tool | 70% |
| Scripts/utilities | 50% |

---

## Documentation Sites

### MkDocs (Python projects)

```yaml
# mkdocs.yml
site_name: Orders API
theme:
  name: material
plugins:
  - search
  - mkdocstrings:
      handlers:
        python:
          options:
            docstring_style: google
nav:
  - Home: index.md
  - API Reference: reference/
  - Getting Started: getting-started.md
```

```bash
# Install instructions: https://squidfunk.github.io/mkdocs-material/getting-started/
#                       https://mkdocstrings.github.io/#installation
mkdocs serve     # preview at http://localhost:8000
mkdocs build     # output to site/
```

### Zensical (successor to Material for MkDocs)

Material for MkDocs reaches end of life on 2027-05-05 (https://github.com/squidfunk/mkdocs-material). Zensical, from the same team, reads the `mkdocs.yml` above unchanged, so MkDocs stays the working build while the two outputs are compared. Migration guide: https://zensical.org/docs/compatibility/mkdocs/migration/

```yaml
# mkdocs.yml: the one optional addition, to keep the Material for MkDocs appearance
theme:
  name: material
  variant: classic     # Zensical theme variant: classic or modern
```

```bash
# Install instructions: https://zensical.org/docs/get-started/
zensical build --strict   # reads mkdocs.yml, output to site_dir (default site/)
zensical serve            # preview at http://localhost:8000
zensical build --clean    # clear the build cache, then rebuild
```

| In the MkDocs project | Zensical 0.1.6 |
|---|---|
| `mkdocstrings` plugin | Supported natively since 0.0.11; the `mkdocstrings-python` handler is a separate package |
| `gen-files` plugin | Not supported; use `autoapi` or `api-autonav`, or run the generation script outside the build |
| `hooks:` key | Not yet supported |
| Template overrides | Rendered with MiniJinja: no calls to arbitrary Python functions |
| `--theme`, `--use-directory-urls`, `--site-dir` flags | Not supported; set `theme.variant`, `use_directory_urls` and `site_dir` in the config |
| `mkdocs gh-deploy`, `mkdocs get-deps` | Not provided; publish with the host's own method and declare dependencies in `pyproject.toml` |

Supported plugins and their differences: https://zensical.org/docs/compatibility/mkdocs/plugins/

A new project starts with `zensical new .`, which writes `docs/index.md`, `docs/markdown.md`, `zensical.toml` and `.github/workflows/docs.yml`.

### Getting Started Guide Structure

```markdown
# Getting Started

## Prerequisites
- Node.js 20+
- API key (obtain at dashboard.example.com)

## Installation
npm install @example/orders-sdk

## Quick Start
// The client reads its key from the ORDERS_API_KEY environment variable.
// Keep the key in a secret store; never put it in source code.
const client = new OrdersClient();
const order = await client.orders.create({ productId: "prod-1", quantity: 1 });

## Next Steps
- [Authentication](./auth.md)
- [Error handling](./errors.md)
- [API reference](./api.md)
```

---

## What NOT to Document

- Obvious getters and setters (`getId()`, `setName()`)
- Private implementation details that change frequently
- Comments that repeat the code (`i++ // increment i`)
- TODO comments in committed code — use issue tracker instead
