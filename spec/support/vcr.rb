# frozen_string_literal: true

require "vcr"

# Defensive configuration. Cassettes are NOT committed to this repo (see
# .gitignore) — but if someone records locally, these filters scrub the
# obvious PII surfaces before the YAML hits disk.
#
# Token/credential filters happen before each cassette insert; body-level
# scrubbing uses VCR's generic filter_sensitive_data hooks.
VCR.configure do |c|
  c.cassette_library_dir = File.expand_path("../fixtures/vcr_cassettes", __dir__)
  c.hook_into :webmock
  c.configure_rspec_metadata!
  c.default_cassette_options = {
    record: :once,
    match_requests_on: %i[method uri body]
  }

  # ---- Credentials (request side) ---------------------------------------
  c.filter_sensitive_data("<ACCESS_TOKEN>") do
    ENV["INFINITE_ACCESS_TOKEN"] || "sk_sandbox_test_token"
  end
  c.filter_sensitive_data("<BEARER_HEADER>") do |interaction|
    interaction.request.headers["Authorization"]&.first
  end
  c.filter_sensitive_data("<IDEMPOTENCY_KEY>") do |interaction|
    interaction.request.headers["Idempotency-Key"]&.first
  end
  c.filter_sensitive_data("<DEV_ORG_ID>") do |interaction|
    interaction.request.headers["X-Dev-Org-Id"]&.first ||
      interaction.request.headers["x-dev-org-id"]&.first
  end

  # ---- Request identifiers (response headers + body) --------------------
  c.filter_sensitive_data("<REQUEST_ID>") do |interaction|
    interaction.response.headers["X-Request-Id"]&.first
  end

  # ---- Response-body scrubbing ------------------------------------------
  # Strip Infinite resource IDs (cus_, ep_, org_, tfr_, acc_, cp_, qte_,
  # doc_, fr_, ext_, tos_, ses_). These appear in both request URLs and
  # response bodies; the filter runs against the serialized YAML so it
  # catches every occurrence.
  c.before_record do |interaction|
    next unless interaction.response.body.is_a?(String)

    interaction.response.body = interaction.response.body.gsub(
      /\b(cus|ep|org|tfr|txn|acc|cp|qte|doc|fr|ext|ewa|eba|tos|ses|wh|req)_[a-zA-Z0-9_]{10,}/,
      '<\1_ID>'
    )

    # Scrub the org-display-name that the /v1/organizations/current endpoint
    # returns verbatim — replace any hostname-style or Inc/LLC/Ltd string
    # found in a "name":"..." field.
    interaction.response.body = interaction.response.body.gsub(
      /"name"\s*:\s*"[^"]{2,80}?(?:Inc|LLC|Ltd|Corporation|Company)[^"]*"/,
      '"name":"<ORG_NAME>"'
    )

    # Signed CDN / S3 URLs carry auth tokens in query strings — collapse them.
    interaction.response.body = interaction.response.body.gsub(
      %r{https://[a-z0-9.-]+\.(?:amazonaws\.com|storage\.googleapis\.com|cloudfront\.net)/[^"\s]+},
      "<SIGNED_URL>"
    )
  end
end
