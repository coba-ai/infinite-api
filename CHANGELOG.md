# Changelog

All notable changes to the `infinite` gem are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versioning follows
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed (v0.2-tracking)

- **Cursor pagination was broken.** API rejects `?page_size=N` (the docs' param) with HTTP 400; accepts `?limit=N` or `?pageSize=N`. `Query#page_size(n)` now sends `limit=n` on the wire; `Query#each_page` extracts only `starting_after` from `page_next` URLs, ignoring the server's self-contradictory echo.
- **DELETE requests now succeed.** Default `Content-Type: application/json` was being sent on empty-body DELETE requests, which the API rejected with 400 "Body cannot be empty when content-type is set." Removed the default header — Faraday's `:json` middleware now only sets it when encoding a body.
- **PUT with dirty-only delta bodies failed on Webhook::Endpoint.** API returns 400 "Failed to update" for partial PUT bodies. Added `updatable_attributes` DSL to restrict payload to a class-declared allow-list; PUT now sends the full updatable set, not just `changed` fields. Webhook::Endpoint declares `updatable_attributes :url, :description, :filterTypes, :metadata` (correctly excluding `disabled`, which is response-only).
- **`.create(**attrs)` rejected undeclared attributes.** API request bodies often have different shapes than response bodies (e.g. Customer POST accepts flat `firstName` / `dateOfBirth`; response nests them in `customerDetails`). Overrode `_assign_attribute` to collect undeclared attrs in `@extra_attrs` and merge them into request payloads. Declared attributes still participate in ActiveModel dirty tracking.

All four fixes were discovered by running the SDK end-to-end against the live sandbox (`script/verify_sandbox.rb`) and verified both against the API and with unit-test lock-ins.

### Added (v0.2-tracking)

- **OpenAPI-synced attributes** on every resource. Replaces the hand-picked
  field lists from v0.1 — `Customer` now has 18 fields (was 10), `Transfer`
  33 (was 14), `Account` 26 (was 9), etc. `script/sync_attrs.rb` + `docs/generated_attrs.txt`
  let future maintainers regenerate from `docs/openapi_production.json`.
- **Snake_case aliases** auto-generated for every camelCase attribute.
  `customer.customer_name` works identically to `customer.customerName`,
  shares dirty tracking, and still serializes as camelCase on the wire.
- **Webhook signature verification** via `Infinite::Webhook.verify!(payload:, signature:, secret:)`.
  HMAC-SHA256 against `X-Provider-Signature`, tolerates `sha256=` prefix,
  raises `Infinite::Webhook::InvalidSignature` on mismatch, constant-time
  comparison via `OpenSSL.fixed_length_secure_compare`.
- **Document upload helper** — `document.upload!(io_or_path)` PUTs file
  bytes to the signed `uploadUrl`, then calls `/confirm` automatically.
  Accepts IO, StringIO, String path, or Pathname.
- **`Infinite::NotSupported`** error, raised when:
  - `.find` / `.all` / `.where` are called on singleton resources
    (`Organization`, `Organization::Configuration`)
  - `.count` is called on a cursor-paginated list (`Transfer`) that would
    otherwise walk every page silently — guides callers toward `.each_page`
    or an explicit `.limit(n)`
- **Retry-After honoring** on 429/503 via faraday-retry 2.x, with jitter
  (`interval_randomness: 0.25`) to avoid thundering-herd retries across
  concurrent clients.
- **Scoped auto-Idempotency-Key**. Only resource creates now auto-attach a
  UUID `Idempotency-Key`; action endpoints (`/submit`, `/cancel`, `/confirm`,
  `/archive`, `/validate`) skip it. Callers can always push a specific key
  via `Infinite.with(idempotency_key: "...") { }`.
- **`Base#id`** now uses `read_attribute_for_validation` (ActiveModel public
  API) instead of poking the `@attributes` store — cleaner, survives
  ActiveModel upgrades.
- RuboCop clean (0 offenses), configured for double-quoted strings and
  SDK-idiomatic short parameter names.

### Changed from v0.1

- `Customer` no longer exposes `firstName` / `lastName` / `legalName` as
  top-level attributes — they live under `customer.customerDetails` per the
  API schema. Callers reading those fields need to update: `customer.customerDetails["firstName"]`
  (or `customer.customer_details["firstName"]`).
- `Transfer` no longer exposes `paymentRail` / `sourceCurrency` / `targetCurrency` /
  `sourceAccountId` / `destAccountId` as top-level — they live in
  `transfer.source` and `transfer.destination` objects.
- `Webhook::Endpoint` field is `filterTypes` (array of event names), not
  `events`. `disabled` (boolean) replaces the previous `status` string.
- `Quote` field set fully revised (now matches OpenAPI spec exactly).
- `Organization` field set fully revised (now matches OpenAPI spec exactly).

## [0.1.0]

### Added (initial release)

- Gem skeleton: `infinite.gemspec`, Gemfile, Rakefile, RSpec setup, RuboCop config
- `Infinite.configure` global singleton + `Infinite.with(**overrides) { }`
  thread-local override block for multi-tenant apps
- Faraday-backed `Infinite::Client` with JSON request/response, retries on
  429/5xx, automatic `Idempotency-Key` on POST, and `ActiveSupport::Notifications`
  instrumentation via `request.infinite`
- Full error hierarchy under `Infinite::APIError` with typed 400/401/403/
  404/409/422/429/500/502/503/504 classes. `RateLimited#retry_after`,
  `ValidationError#errors_by_field`, and `#request_id` on every error
- `Infinite::Base` — ActiveModel-backed AR-like superclass
- `Infinite::Query` lazy chainable relations with transparent offset + cursor
  pagination walking
- `action :name, verb:, path:, on:` DSL for custom action endpoints
- `has_many` / `belongs_to` lazy associations
- Singleton resource support via `singleton! path`
- Resource classes for every documented Infinite API tag
- Module-form operations: `Infinite::Verification`, `Infinite::Sandbox`
- Rails integration: Railtie (explicit config only), `rails g infinite:install`
  generator + initializer template, dev-mode request log subscriber
- Test infrastructure: WebMock + VCR with token-filtering
- `script/regen_docs.sh` + `rake regen_docs` for keeping local API surface docs current
