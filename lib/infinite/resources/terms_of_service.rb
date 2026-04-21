# frozen_string_literal: true

module Infinite
  # Two-step Terms of Service acceptance flow:
  #   1. ToS.initiate(customerId: ...) → returns a record with an id,
  #      agreement booleans at false
  #   2. record.accept!(infiniteAgreementsAccepted: true, ...) — sets
  #      booleans to true with IP/timestamp capture
  #   3. ToS.find(id) or record.reload for the final state
  #
  # API docs: https://docs.infinite.dev/api-reference/terms-of-service/initiate-tos-acceptance.md
  class TermsOfService < Base
    collection_path "/v1/tos"
    disable :update, :destroy

    # Attributes synced from openapi_production.json — 7 fields.
    attribute :id,                         :string
    attribute :customerId,                 :string
    attribute :organizationId,             :string
    attribute :infiniteAgreementsAccepted, :boolean
    attribute :ereborAgreementsAccepted,   :boolean
    attribute :acceptedAt,                 :string # API returns strings, not datetimes here
    attribute :createdAt,                  :string

    # POST /v1/tos
    def self.initiate(**attrs)
      create(**attrs)
    end

    # POST /v1/tos/{id}/accept
    action :accept
  end
end
