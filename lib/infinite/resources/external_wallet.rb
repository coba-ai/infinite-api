# frozen_string_literal: true

module Infinite
  # External crypto wallet owned by a customer (or third-party).
  # Created/updated via the API; no list/find/destroy exposed.
  #
  # API docs:
  #   https://docs.infinite.dev/api-reference/external-wallets/create-an-external-wallet.md
  class ExternalWallet < Base
    collection_path "/v1/external-wallets"
    disable :find, :destroy

    # Attributes synced from openapi_production.json — 11 fields.
    attribute :id,                :string
    attribute :customerId,        :string
    attribute :counterpartyId,    :string
    attribute :walletAddress,     :string
    attribute :chains                          # supported chains array
    attribute :currencies                      # supported currencies array
    attribute :externalReference, :string
    attribute :isThirdParty,      :boolean
    attribute :custodyType,       :string     # SELF_HOSTED | CUSTODIAL | ...
    attribute :beneficiaryType,   :string     # required for third-party recipients
    attribute :beneficiaryName,   :string
    attribute :beneficiaryAddress
  end
end
