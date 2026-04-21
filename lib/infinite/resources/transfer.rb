# frozen_string_literal: true

module Infinite
  # A money movement — fiat, crypto, or cross-rail.
  # List endpoint uses *cursor* pagination (page_size / starting_after / page_next),
  # unlike most list endpoints which are offset-based. {Infinite::Query} detects
  # the mode from the response and walks pages transparently.
  #
  # Source and destination details live in nested objects (+source+,
  # +destination+) — read via +transfer.source["rail"]+ etc.
  #
  # Actions:
  #   transfer.submit!   — POST /v1/transfers/{id}/submit   (DRAFT → processing)
  #   transfer.cancel!   — POST /v1/transfers/{id}/cancel
  #   transfer.fund_from_balance!(customerId: ...) — PATCH /v1/transfers/{id}/fund-from-balance
  #
  # API docs: https://docs.infinite.dev/api-reference/transfers/create-a-new-transfer.md
  class Transfer < Base
    collection_path "/v1/transfers"

    # Attributes synced from openapi_production.json — 33 fields.
    attribute :id,                  :string    # tfr_xxx
    attribute :organizationId,      :string
    attribute :clientReferenceId,   :string
    attribute :sourceCustomerId,    :string
    attribute :destCustomerId,      :string    # deprecated
    attribute :counterpartyId,      :string
    attribute :flow,                :string
    attribute :status,              :string
    attribute :source                          # nested: rail/currency/account/amount
    attribute :destination                     # nested: rail/currency/account/amount
    attribute :sourceAmount
    attribute :destinationAmount
    attribute :quoteId,             :string
    attribute :developerFeeFixed,   :string
    attribute :developerFeePercent, :float
    attribute :depositInstructions
    attribute :createdAt,           :datetime
    attribute :updatedAt,           :datetime
    attribute :legs                            # array of leg objects
    attribute :currentLegIndex,     :float
    attribute :fundingNeeded,       :boolean
    attribute :isThirdParty,        :boolean
    attribute :remarks,             :string
    attribute :internalRemarks,     :string
    attribute :uetr,                :string    # SWIFT UETR
    attribute :systemRemark,        :string
    attribute :counterparty
    attribute :correspondentBank
    attribute :documentIds
    attribute :sourceAccount
    attribute :destinationAccount
    attribute :destinationCustomer
    attribute :sourceCustomer

    action :submit                                      # POST /v1/transfers/{id}/submit
    action :cancel                                      # POST /v1/transfers/{id}/cancel
    action :fund_from_balance, verb: :patch, path: "fund-from-balance"
  end
end
