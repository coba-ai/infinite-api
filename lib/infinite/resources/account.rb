# frozen_string_literal: true

module Infinite
  # Virtual and external bank/wallet account.
  # The API exposes accounts as read-only (no POST/PATCH/DELETE on /v1/accounts).
  # Accounts are created indirectly via customers / fixed-routes / external-accounts.
  #
  # API docs:
  #   https://docs.infinite.dev/concepts/accounts.md
  #   https://docs.infinite.dev/api-reference/accounts/get-account-by-id.md
  class Account < Base
    collection_path "/v1/accounts"
    disable :create, :update, :destroy

    # Attributes synced from openapi_production.json — 26 fields.
    attribute :id,                 :string # vba_ / vwa_ / inb_ / inw_ / eba_ / ewa_ prefixed
    attribute :customerId,         :string
    attribute :type,               :string
    attribute :externalReference,  :string
    attribute :bankDetails
    attribute :walletDetails
    attribute :status, :string
    attribute :currencyCodes
    attribute :virtualBankAccount
    attribute :virtualWallet
    attribute :proxyDetails
    attribute :isThirdParty,       :boolean
    attribute :counterpartyId,     :string
    attribute :referenceId,        :string
    attribute :originCapable,      :boolean
    attribute :originAccountId,    :string
    attribute :metadata
    attribute :createdAt,          :datetime
    attribute :updatedAt,          :datetime
    attribute :created,            :boolean   # true only on idempotent create
    attribute :lastSentAt,         :datetime
    attribute :lastReceivedAt,     :datetime
    attribute :customer                       # expanded customer, if requested
    attribute :sweepTargetAccount
    attribute :counterparty
    attribute :screeningStatus, :string

    # GET /v1/accounts/{id}/virtual-accounts — sub-accounts that sweep into this one.
    def virtual_accounts
      Infinite.client.get("#{self.class.member_path(id)}/virtual-accounts").data
    end

    # GET /v1/accounts/{id}/history — transfers where this account is source or destination.
    def transfer_history(**params)
      Infinite.client.get("#{self.class.member_path(id)}/history", params).data
    end

    # GET /v1/accounts/customer/{customerId}
    def self.for_customer(customer_id, **params)
      Infinite.client.get("#{collection_path}/customer/#{customer_id}", params).data
    end
  end
end
