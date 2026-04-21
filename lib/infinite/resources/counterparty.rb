# frozen_string_literal: true

module Infinite
  # The other side of a transfer.
  # No PATCH/DELETE exposed by the API; create + read only.
  #
  # API docs: https://docs.infinite.dev/api-reference/counterparties/create-a-counterparty.md
  class Counterparty < Base
    collection_path "/v1/counterparties"
    disable :update, :destroy

    # Attributes synced from openapi_production.json — 6 fields.
    attribute :id,              :string
    attribute :name,            :string    # Legal name
    attribute :beneficiaryType, :string    # individual | business
    attribute :address
    attribute :createdAt,       :datetime
    attribute :updatedAt,       :datetime
  end
end
