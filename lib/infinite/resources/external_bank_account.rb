# frozen_string_literal: true

module Infinite
  # External bank account — a bank account owned by the customer or a
  # third-party, used as source or destination of transfers.
  # Payload shape covers multiple rails (SWIFT, SEPA, ACH, IBAN, proxy).
  # No list/find endpoints exposed.
  #
  # API docs:
  #   https://docs.infinite.dev/api-reference/external-bank-accounts/create-an-external-account.md
  class ExternalBankAccount < Base
    collection_path "/v1/external-bank-accounts"
    disable :find, :destroy

    # Attributes synced from openapi_production.json (request body schema) — 20 fields.
    attribute :id,                 :string
    attribute :customerId,         :string
    attribute :counterpartyId,     :string
    attribute :beneficiaryName,    :string
    attribute :paymentRails                    # array of rail identifiers
    attribute :beneficiaryType,    :string     # individual | business
    attribute :isThirdParty,       :boolean
    attribute :metadata
    attribute :aliasType,          :string     # required for proxy rails
    attribute :aliasValue,         :string     # required for proxy rails
    attribute :beneficiaryAddress
    attribute :beneficiaryPhone,   :string
    attribute :bankName,           :string
    attribute :bankAddress
    attribute :swiftBic,           :string
    attribute :iban,               :string
    attribute :accountNumber,      :string
    attribute :routingNumber,      :string
    attribute :branchCode,         :string
    attribute :bankAccountType,    :string     # checking | savings (for US ACH)
    attribute :currencyCodes                   # ISO 4217 codes this account accepts

    # POST /v1/external-bank-accounts/validate — pre-flight bank code validation.
    # Returns raw enrichment result (not an ExternalBankAccount instance).
    def self.validate(**params)
      Infinite.client.post("#{collection_path}/validate", params, idempotent: false).data
    end
  end
end
