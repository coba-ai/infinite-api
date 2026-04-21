# frozen_string_literal: true

module Infinite
  # A currency conversion quote.
  # Immutable after creation — no PATCH/DELETE endpoints.
  # Use the Idempotency-Key header on create (auto-attached by the SDK).
  #
  # API docs: https://docs.infinite.dev/api-reference/quotes/create-a-quote.md
  class Quote < Base
    collection_path "/v1/quotes"
    disable :update, :destroy

    # Attributes synced from openapi_production.json — 12 fields.
    attribute :id, :string # only present for held quotes
    attribute :sourceAmount
    attribute :destinationAmount
    attribute :exchangeRate, :string # inclusive of all fees
    attribute :infiniteFee
    attribute :developerFee
    attribute :sourceRail,        :string
    attribute :destinationRail,   :string
    attribute :expiresAt,         :datetime  # only present for held quotes
    attribute :createdAt,         :datetime
    attribute :lockable,          :boolean   # can be locked for 24 hours
    attribute :route
  end
end
