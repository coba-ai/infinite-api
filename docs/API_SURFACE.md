# Infinite API — Surface Map

> Phase 1 discovery output. Source of truth for SDK design.
> Captured: 2026-04-20
> Docs fetched via `.md` URL with Mintlify passcode auth (`POST /login/callback/password` → `mintlify_end_user_auth` cookie).
> Machine-readable spec: `openapi_production.json` (332KB, 62 paths, 138 schemas).

## Base URLs & versioning

| Environment | Base URL                           |
| ----------- | ---------------------------------- |
| Sandbox     | `https://sandbox.api.infinite.dev` |
| Production  | `https://api.infinite.dev`         |

- All endpoints are prefixed with `/v1/` (except `GET /health`).
- URI versioning — no version header.

## Authentication

Primary scheme: **HTTP Bearer** in `Authorization` header.

```
Authorization: Bearer sk_live_...    # production
Authorization: Bearer sk_sandbox_... # sandbox
Content-Type: application/json
```

OpenAPI also declares an `X-API-Key` apiKey scheme (same value, different header). Bearer is the documented default — SDK will use it.

Optional header (development/testing): `x-dev-org-id: org_...` — for organization impersonation. Expose as per-request override.

Webhook ingress uses `X-Provider-Signature` (HMAC) — out of scope for SDK's outbound client; will add a `Infinite::Webhook.verify!` helper in Phase 6 Future Considerations.

## Response envelope

### Success (collection)
```json
{ "data": [...], "total": 150, "limit": 20, "offset": 0 }
```

### Success (cursor collection, used by `/transfers`)
```json
{
  "data": [...],
  "has_more": true,
  "page_size": 20,
  "page_next": "https://api.infinite.dev/v1/transfers?starting_after=txn_xyz&page_size=20",
  "page_prev": null,
  "url": "https://api.infinite.dev/v1/transfers?page_size=20&starting_after=txn_abc"
}
```

### Success (single resource)
```json
{ "data": { ... }, "meta": { ... } }
```
Some endpoints return the resource hash directly without a `data` wrapper — the SDK's response parser will detect and unwrap consistently.

### Error
```json
{
  "error": "ValidationError",
  "message": "Invalid request parameters",
  "statusCode": 400,
  "details": [{ "field": "email", "message": "Invalid email format", "value": "x" }],
  "requestId": "req_1234567890abcdef"
}
```

## Error → Ruby error mapping

| HTTP | API `error`               | Ruby class                    |
| ---- | ------------------------- | ----------------------------- |
| 400  | `BadRequestError`         | `Infinite::BadRequest`        |
| 401  | `UnauthorizedError`       | `Infinite::Unauthorized`      |
| 403  | `ForbiddenError`          | `Infinite::Forbidden`         |
| 404  | `NotFoundError`           | `Infinite::NotFound`          |
| 409  | `ConflictError`           | `Infinite::Conflict`          |
| 422  | `ValidationError`         | `Infinite::ValidationError`   |
| 429  | `RateLimitError`          | `Infinite::RateLimited`       |
| 500  | `InternalServerError`     | `Infinite::ServerError`       |
| 502  | `BadGatewayError`         | `Infinite::BadGateway`        |
| 503  | `ServiceUnavailableError` | `Infinite::ServiceUnavailable`|
| 504  | `GatewayTimeoutError`     | `Infinite::GatewayTimeout`    |

Every error exposes `#status`, `#error_type`, `#message`, `#details`, `#request_id`, `#body`, `#response`.

## Pagination

- **Offset** (default for most list endpoints): `limit`, `offset`. Response: `data`, `total`, `limit`, `offset`.
  - `limit`: 1–1000, default 50.
- **Cursor** (transfers only, and possibly future high-volume endpoints): `page_size`, `starting_after`. Response: `data`, `has_more`, `page_size`, `page_next`, `page_prev`.

SDK detects cursor mode from presence of `has_more` / `page_next` in response. `Query#each` walks pages transparently for both.

## Idempotency

POST endpoints (create-a-transfer, create-a-quote, etc.) accept `Idempotency-Key` header. SDK will:
- Auto-generate UUID for every POST unless caller supplies one
- Expose `Infinite::Customer.create(**attrs, idempotency_key: "...")` and per-request `Infinite.with(idempotency_key: "...") { ... }`

## Filtering & sorting

List endpoints support ad-hoc query params (e.g., `?status=ACTIVE&countryCode=US&sort=-createdAt`). `Infinite::Query#where(status: "ACTIVE")` and `.order("-createdAt")` map directly.

## Data conventions

- **IDs**: strings (e.g., `cus_...`, `txn_...`, `acc_...`)
- **Enums**: SCREAMING_SNAKE_CASE (`PENDING`, `ACTIVE`). Exception: payment rails lowercase (`ach`, `wire`, `swift`, `sepa`).
- **Dates**: `YYYY-MM-DD`
- **Timestamps**: ISO 8601 (`2026-01-09T14:30:00Z`)
- **Country codes**: ISO 3166-1 alpha-2
- **Currency codes**: ISO 4217 (incl. `USDC`)

## Resources (14 tags, 62 endpoints)

### accounts (5) — read-only
- `GET /v1/accounts` — list all
- `GET /v1/accounts/{id}` — get by id (supports `?expand=`)
- `GET /v1/accounts/{id}/virtual-accounts` — sweep children
- `GET /v1/accounts/{id}/history` — transfer history
- `GET /v1/accounts/customer/{customerId}` — by customer

### counterparties (3)
- `POST /v1/counterparties` — create
- `GET /v1/counterparties` — list
- `GET /v1/counterparties/{id}` — get

### customers (25) — polymorphic (individual vs business), nested associated entities
- **CRUD**: `POST /v1/customers/individuals`, `POST /v1/customers/businesses`, `POST /v1/customers` (legacy), `GET /v1/customers`, `GET /v1/customers/{id}`, `PATCH /v1/customers/{id}`, `DELETE /v1/customers/{id}` (archive)
- **Verification actions**: `POST /v1/customers/{id}/verification/individual`, `/business`, `/verification` (legacy), `POST /v1/customers/{id}/submit`
- **Sub-reads**: `GET /v1/customers/{customerId}/treasury`, `/transfers`, `/fixed-routes`, `/compliance`, `/unmatched-deposits`
- **Associated entities** (individuals/businesses nested under a customer):
  - `POST /v1/customers/{customerId}/associated_individuals|businesses|entities`
  - `GET|PATCH|DELETE /v1/customers/{customerId}/associated_entities/{id}`
  - `PATCH /v1/customers/{customerId}/associated_individuals|businesses/{id}`
  - `POST /v1/customers/{customerId}/associated_entities/{id}/verification-link`

SDK modeling:
- `Infinite::Customer` with factory methods `create_individual`, `create_business` (and legacy `create`)
- `customer.submit!`, `customer.archive!`, `customer.compliance`, `customer.treasury_balances`, `customer.unmatched_deposits`
- `customer.associated_individuals`, `customer.associated_businesses`, `customer.associated_entities` — scoped collections
- `customer.transfers` / `customer.fixed_routes` / `customer.accounts` (via `GET /v1/accounts/customer/{customerId}`)

### documents (5)
- `POST /v1/documents` — create upload request (returns signed URL)
- `POST /v1/documents/{id}/confirm` — confirm upload complete
- `POST /v1/documents/{id}/archive`
- `GET /v1/documents` / `GET /v1/documents/{id}`

SDK modeling: `Infinite::Document.create_upload_request(...)`, instance `#confirm!`, `#archive!`. File upload to S3 signed URL is caller's responsibility in v1 (maybe helper in Future Considerations).

### external-bank-accounts (3)
- `POST /v1/external-bank-accounts`, `PATCH /v1/external-bank-accounts/{id}`, `POST /v1/external-bank-accounts/validate`

Note: no list or get-by-id. Treated as attached sub-resources of customers.

### external-wallets (2)
- `POST /v1/external-wallets`, `PATCH /v1/external-wallets/{id}`

### fixed-routes (5)
- `POST /v1/fixed-routes/virtual-bank-accounts` — virtual bank route
- `POST /v1/fixed-routes/virtual-wallets` — virtual wallet route
- `GET /v1/fixed-routes/{id}` / `PATCH /v1/fixed-routes/{id}`
- `POST /v1/fixed-routes/validate`

SDK modeling: `Infinite::FixedRoute.create_virtual_bank_account`, `.create_virtual_wallet`, `.validate`. Instances support `find` + `update`.

### health (1) — unauthenticated
- `GET /health` — `Infinite.healthy?` returns boolean

### organizations (4) — singleton (no id)
- `GET|PATCH /v1/organizations/current`
- `GET|PUT /v1/organizations/current/config`

SDK modeling: `Infinite::Organization.current`, `Infinite::Organization.current.update(...)`, `Infinite::Organization.config`, `Infinite::Organization.config.update(...)`. Not a typical `find(id)` resource.

### quotes (2)
- `POST /v1/quotes` — idempotent creation required
- `GET /v1/quotes/{id}`

Quotes are immutable after creation (no PATCH/DELETE). SDK class will disable `update`/`destroy`.

### sandbox (4) — sandbox-only test helpers
- `PUT /v1/sandbox/customers/{id}/status` — force verification status
- `POST /v1/sandbox/accounts/{id}/fund-in`
- `POST /v1/sandbox/transfers/{id}/simulate`
- `PUT /v1/sandbox/transfers/{transferId}/legs/{legId}/status`

SDK modeling: `Infinite::Sandbox` module with module methods. Will raise `Infinite::SandboxOnly` if called against prod base URL.

### terms-of-service (3)
- `POST /v1/tos` — initiate, returns id
- `POST /v1/tos/{id}/accept`
- `GET /v1/tos/{id}`

SDK modeling: `Infinite::TermsOfService.initiate`, instance `#accept!`, `#status`.

### transfers (7) — cursor-paginated listing
- `POST /v1/transfers` (idempotent), `GET /v1/transfers` (cursor pagination), `GET|PATCH /v1/transfers/{id}`
- Actions: `POST /v1/transfers/{id}/submit`, `/cancel`, `PATCH /v1/transfers/{id}/fund-from-balance`

### verification (3)
- `POST /v1/verification/initiate`
- `GET /v1/verification/sessions/{sessionId}/config`
- `GET /v1/verification/customers/{customerId}` — status

SDK modeling: `Infinite::Verification.initiate(...)`, `Infinite::Verification.session_config(session_id)`, `Infinite::Verification.status(customer_id)`. Doesn't fit the AR CRUD pattern — expose as module methods.

### webhooks (4) — note: path is `/endpoints`, not `/webhooks`
- `GET|POST /v1/webhooks/endpoints`
- `PUT|DELETE /v1/webhooks/endpoints/{endpointId}`

SDK modeling: `Infinite::Webhook::Endpoint` (module-namespaced). Maps `PUT` to `save` on existing records (most other resources use `PATCH`).

## Behaviors not uniform across resources — design notes

1. **Primary-key URL param name varies**: `{id}`, `{customerId}`, `{endpointId}`, `{sessionId}`. The *response* always uses `id` as the record's key field. Base class handles this via `primary_key` (the field name on the record, default `:id`) separately from path templates.

2. **Update verb varies**: most use `PATCH`, webhooks use `PUT`. Base class exposes `update_verb` (default `:patch`).

3. **Delete semantics vary**: `DELETE /v1/customers/{id}` is an *archive*, not a hard delete. `DELETE /v1/webhooks/endpoints/{id}` is a real delete. Base class's `destroy` sends the HTTP DELETE; the API decides; we document the semantics per resource.

4. **Collection path ≠ resource root**: e.g., webhooks live at `/v1/webhooks/endpoints`, not `/v1/webhooks`. Base class uses `collection_path` (default inferred from class name).

5. **Polymorphic creates** (Customer, FixedRoute): multiple create endpoints per class. Modeled with explicit factory methods, not a generic `create`.

6. **Action endpoints**: `/submit`, `/cancel`, `/archive`, `/accept`, `/confirm`, `/validate`, `/fund-from-balance`. Modeled with explicit instance methods that hit `POST collection_path/{id}/{action}`. Base class provides `action(name, verb: :post)` DSL.

7. **Singleton resources** (Organization): no `find(id)`, only `current`. Separate `SingletonBase` or opt-out flag.

8. **Module-namespaced non-AR operations** (Verification, Sandbox): not all endpoints map to CRUD. Exposed as module methods that still go through the same Client.

## Rate limiting

OpenAPI spec doesn't declare explicit rate-limit headers. Assume standard:
- `Retry-After` on 429
- `X-RateLimit-Remaining` / `X-RateLimit-Limit` if present

Client captures these and exposes on `Infinite::RateLimited#retry_after`. Faraday::Retry will back off on 429/502/503/504.

## Open questions (won't block Phase 2)

- Exact `request_id` header name from API responses — guessing `X-Request-Id`; will confirm from first live response and adjust `ErrorHandler` middleware.
- Whether `expand=` on GETs is universal or per-endpoint — OpenAPI declares `expand` param on some but not all. SDK exposes `Query#expand(*assocs)` and sends `?expand=` unconditionally; server ignores if unsupported.

---

## Live sandbox verification (2026-04-21)

Read-only probes run against `sandbox.api.infinite.dev` with a real sandbox key. Findings reconciled against the SDK and documented below.

### ✅ Confirmed working
- `GET /health` — 200, unauthenticated. `{ status, timestamp, version, node_env, environment, database }`. SDK's `Infinite.healthy?` correct.
- `GET /v1/organizations/current` — 200. Returns resource **unwrapped** (no `data:` envelope). SDK handles via fallback in `Response#data`. All 13 declared attributes present, values match types.
- `GET /v1/customers?limit=5` — 200. Offset envelope exact: `{ data: [], total, limit, offset }`.
- `GET /v1/accounts?limit=5` — 200. Offset envelope.
- `GET /v1/counterparties?limit=5` — 200. Offset envelope.
- `GET /v1/transfers?limit=5` — 200. Cursor envelope: `{ data, has_more, page_size, url, page_next, page_prev }`.
- `GET /v1/webhooks/endpoints` — 200. Returns a **raw JSON array** (`[]`), no envelope. SDK handles via non-Hash fallback.
- `GET /v1/quotes/{bogus}` — 404. Error envelope (see below).

### ⚠️ Discrepancies vs original assumptions

1. **Cursor-pagination param name was wrong.** Docs said `?page_size=N` but the API rejects it with HTTP 400 `"property page_size should not exist"`. Actually accepts `?limit=N` or `?pageSize=N` (camelCase). Response body still echoes `page_size` (snake_case), so the `page_next` URL the server hands back contains a param IT itself will reject on follow. **Fixed**: `Query#page_size(n)` now normalizes to `limit` on the wire, and `next_page_params` extracts only `starting_after` from `page_next` URLs (ignoring the echoed `page_size`).

2. **Error envelope lacks `error` field.** Actual shape:
   ```json
   { "statusCode": 404, "message": "...", "timestamp": "...", "requestId": "..." }
   ```
   Docs/Phase 1 reference showed `{ error, message, statusCode, details, requestId }`. No `error` type string, no `details` array (on 404 at least — may differ on 422). SDK's `APIError#error_type` will be nil for these responses; status-based class mapping still works.

3. **`X-Request-Id` response header absent.** Request IDs live only in response body as `requestId`. SDK reads header first, body as fallback — still works correctly.

4. **Singleton responses unwrapped.** `/v1/organizations/current` returns the resource at top level, not under `data:`. SDK's `Response#data` fallback handles this.

5. **Webhook endpoints list returns a bare array**, not `{ data: [...] }`. SDK's non-Hash fallback returns the array as-is.

6. **Enum case not uniform.** `organization.status` is `"active"` (lowercase), not `"ACTIVE"` — contrary to the docs' "SCREAMING_SNAKE_CASE except rails" rule. Informational; SDK doesn't enforce case.

### ✅ Write paths verified (live sandbox, 2026-04-21)

End-to-end SDK calls against real endpoints, each proving the response shape matches the OpenAPI-synced attributes.

| Flow                                               | Result                                 |
| -------------------------------------------------- | -------------------------------------- |
| `Customer.create_individual(flat fields)`          | ✓ 201 → attrs populate, `customerDetails` nested in response |
| `Customer.find(id)`                                | ✓ 200                                  |
| `Customer#update(email:)`                          | ✓ 200 via PATCH                        |
| `Customer#archive!` (DELETE)                       | ✓ 200                                  |
| `Customer.create_individual!(bad fields)` → 400    | ✓ error envelope captured              |
| `Webhook::Endpoint.create(...)`                    | ✓ 201                                  |
| `Webhook::Endpoint#update(description:)` via PUT   | ✓ 200 (needs `updatable_attributes` + full-body PUT) |
| `Webhook::Endpoint#destroy`                        | ✓ 200 (needs Content-Type fix)         |
| `Quote.create(...)`                                | ✓ 201, id nil for unheld quote         |

### ⚠️ Request-body schema ≠ response schema (per-resource quirks)

Many endpoints accept a DIFFERENT attribute set on write than they return on read. The SDK's permissive `_assign_attribute` lets undeclared attrs flow through to the wire body, and `updatable_attributes` restricts PUT bodies where needed.

- **Customer POST** (`CreateIndividualCustomerDto`): flat top-level fields — `customerName`, `email`, `countryCode`, `firstName`, `lastName`, `middleName`, `dateOfBirth`, `phone`, `occupation`, `sourceOfIncome`, etc. Response nests individual fields under `customerDetails`.
- **Customer PATCH** (`UpdateCustomerDto`): narrower — only `email`, `countryCode`, `customerDetails`, `addresses`, `preferences`. `customerName` is NOT updatable.
- **Webhook::Endpoint PUT** (`UpdateEndpointDto`): only `url`, `description`, `filterTypes`, `metadata`. NOT `disabled` (response-only). Server returns 400 "Failed to update" on partial body — **full body required**.
- **Quote POST** (`CreateQuoteDto`): `sourceAmount: { rawValue, currency }`, `sourceCurrency`, `destinationCurrency`, `payinMethod` / `payoutMethod` (SCREAMING_SNAKE: `"ACH"`, `"ETHEREUM"`, etc.). NO `sourceRail`/`destinationRail` on create — those are response-only.

### ⚠️ Additional SDK fixes from live verification

1. **DELETE with empty body + Content-Type: application/json → 400** "Body cannot be empty when content-type is set." Fixed by removing the default `Content-Type` header in `Connection.build`; Faraday's `:json` middleware now sets it only when there's a body to encode.

2. **Validation error envelope is 400, not 422.** And `details: []` is always empty — all field errors are comma-joined into the `message` string. `ValidationError#errors_by_field` will return `{}` against real responses; parse `#message` for human-readable errors. (Could add a `message`-parsing fallback as future work.)

3. **Enum case is not uniform.** `organization.status` = `"active"` (lowercase) but `customer.type` = `"INDIVIDUAL"` (SCREAMING_SNAKE). Docs' claimed rule doesn't hold universally. SDK doesn't enforce — keep values as strings.

### ❌ Still unverified (no test data in sandbox)

- Transfer, Account, Counterparty, Document, ExternalBankAccount, ExternalWallet, FixedRoute, TermsOfService attribute shapes — endpoints reachable, lists empty
- Cursor pagination walking across multiple pages (have 0 transfers; single-page verified)
- Nested `source`/`destination`/`legs` on Transfer
- `Idempotency-Key` actually deduplicates
- Document signed-URL upload end-to-end (helper wired, not exercised)
