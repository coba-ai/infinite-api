# frozen_string_literal: true

module Infinite
  # A virtual bank account or wallet that automatically sweeps deposits
  # into a sweep-target account.
  #
  # Two polymorphic create endpoints:
  #   FixedRoute.create_virtual_bank_account(...)   # POST /v1/fixed-routes/virtual-bank-accounts
  #   FixedRoute.create_virtual_wallet(...)         # POST /v1/fixed-routes/virtual-wallets
  #
  # Plus a pre-flight validator:
  #   FixedRoute.validate(...)                      # POST /v1/fixed-routes/validate
  #
  # API docs:
  #   https://docs.infinite.dev/api-reference/fixed-routes/create-a-virtual-bank-account-fixed-route.md
  class FixedRoute < Base
    collection_path "/v1/fixed-routes"
    disable :create, :destroy

    # Attributes synced from openapi_production.json — 16 fields.
    attribute :id,                   :string   # same as source account ID
    attribute :customerId,           :string
    attribute :type,                 :string
    attribute :status,               :string
    attribute :enabled,              :boolean  # when false, deposits land but do not sweep
    attribute :sourceAccount
    attribute :destinationCurrency,  :string
    attribute :destinationRail,      :string
    attribute :sweepTargetAccountId, :string
    attribute :sweepTargetAccount
    attribute :developerFeeFixed,    :string   # minor units of source currency
    attribute :developerFeePercent,  :float    # decimal (0.01 = 1%)
    attribute :refundAddress,        :string
    attribute :correspondentBank
    attribute :createdAt,            :datetime
    attribute :updatedAt,            :datetime

    def self.create_virtual_bank_account(**attrs)
      response = Infinite.client.post("#{collection_path}/virtual-bank-accounts", attrs, idempotent: true)
      new_from_api(response.data)
    end

    def self.create_virtual_wallet(**attrs)
      response = Infinite.client.post("#{collection_path}/virtual-wallets", attrs, idempotent: true)
      new_from_api(response.data)
    end

    # POST /v1/fixed-routes/validate — pre-flight; not a create.
    def self.validate(**params)
      Infinite.client.post("#{collection_path}/validate", params, idempotent: false).data
    end
  end
end
