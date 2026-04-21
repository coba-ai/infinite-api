# frozen_string_literal: true

module Infinite
  # The current organization (singleton — there is no /v1/organizations/{id}).
  # Use +Infinite::Organization.current+ to fetch, then +update+ / +save+.
  # Per-network payout/refund config is a nested singleton: +Organization.config+.
  #
  # API docs:
  #   https://docs.infinite.dev/api-reference/organizations/get-current-organization-details.md
  class Organization < Base
    singleton! "/v1/organizations/current"
    update_verb :patch

    # Attributes synced from openapi_production.json — 13 fields.
    attribute :id,                              :string
    attribute :workosOrganizationId,            :string
    attribute :slug,                            :string
    attribute :name,                            :string
    attribute :logoUrl,                         :string
    attribute :domains
    attribute :status, :string
    attribute :allowProfilesOutsideOrganization, :boolean
    attribute :customerId,                      :string
    attribute :slackChannelId,                  :string
    attribute :metadata
    attribute :createdAt,                       :datetime
    attribute :updatedAt,                       :datetime

    # Accessor for the org-level configuration singleton.
    def self.config
      Configuration.current
    end

    # Nested singleton for per-network payout/refund addresses.
    # Uses PUT (not PATCH) — the API replaces the full config.
    class Configuration < Base
      singleton! "/v1/organizations/current/config"
      update_verb :put

      # Hash-shaped payloads — typeless attributes pass values through as-is.
      attribute :feePayoutAddresses
      attribute :refundAddresses
    end
  end
end
