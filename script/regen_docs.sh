#!/usr/bin/env bash
# Re-fetches Infinite docs (markdown + OpenAPI) into docs/ so the SDK's
# design reference stays current. Requires the passcode for the docs site.
#
# Usage:
#   INFINITE_DOCS_PASSCODE=... script/regen_docs.sh
#
# Outputs under docs/:
#   llms.txt                    — page index
#   01_introduction.md          — intro + conventions
#   openapi_production.json     — full API spec
#   openapi_sandbox.json        — sandbox API spec
#   ref_*.md                    — selected reference doc pages

set -euo pipefail

cd "$(dirname "$0")/.."

PASSCODE="${INFINITE_DOCS_PASSCODE:-}"
if [ -z "$PASSCODE" ]; then
  echo "error: set INFINITE_DOCS_PASSCODE=<passcode> before running" >&2
  exit 1
fi

COOKIE=$(mktemp)
trap 'rm -f "$COOKIE"' EXIT

echo "→ authenticating with docs site"
curl -fsS -c "$COOKIE" -X POST 'https://docs.infinite.dev/login/callback/password' \
  -H 'Content-Type: application/json' \
  -H 'Origin: https://docs.infinite.dev' \
  -H 'Referer: https://docs.infinite.dev/login' \
  -d "{\"password\":\"${PASSCODE}\"}" >/dev/null

mkdir -p docs

echo "→ fetching llms.txt + intro"
curl -fsSL -b "$COOKIE" 'https://docs.infinite.dev/llms.txt'                         -o docs/llms.txt
curl -fsSL -b "$COOKIE" 'https://docs.infinite.dev/api-reference/introduction.md'   -o docs/01_introduction.md

echo "→ fetching OpenAPI specs"
curl -fsSL 'https://api.infinite.dev/api-json'         -o docs/openapi_production.json
curl -fsSL 'https://sandbox.api.infinite.dev/api-json' -o docs/openapi_sandbox.json

echo "→ fetching selected reference pages"
for p in \
  "api-reference/customers/get-customer-by-id" \
  "api-reference/customers/create-a-new-individual-customer" \
  "api-reference/customers/get-all-customers" \
  "api-reference/transfers/create-a-new-transfer" \
  "api-reference/transfers/list-transfers" \
  "api-reference/accounts/get-account-by-id" \
  "guides/error-handling" \
  "guides/idempotency" \
  "guides/webhooks" \
  "authentication"
do
  fname="ref_$(echo "$p" | sed 's|/|__|g').md"
  curl -fsSL -b "$COOKIE" "https://docs.infinite.dev/${p}.md" -o "docs/${fname}"
done

echo "✓ docs regenerated under ./docs"
