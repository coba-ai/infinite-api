# frozen_string_literal: true

module Infinite
  # A customer record — individual or business.
  # The API exposes polymorphic create endpoints; prefer the type-specific
  # factories over the legacy generic +create+:
  #
  #   Infinite::Customer.create_individual(email: "ada@x", customerDetails: {...})
  #   Infinite::Customer.create_business(legalName: "Acme Ltd", customerDetails: {...})
  #
  # Type-specific details (firstName, lastName, legalName, etc.) are nested
  # under +customerDetails+ — not top-level. Use +customer.customerDetails+
  # to read them.
  #
  # API docs:
  #   https://docs.infinite.dev/api-reference/customers/get-customer-by-id.md
  #   https://docs.infinite.dev/api-reference/customers/create-a-new-individual-customer.md
  class Customer < Base
    collection_path "/v1/customers"

    # Attributes synced from openapi_production.json — 18 fields.
    attribute :id,                   :string    # Customer ID
    attribute :customerName,         :string
    attribute :organizationId,       :string
    attribute :type,                 :string    # INDIVIDUAL | BUSINESS
    attribute :status,               :string    # DRAFT | PENDING | ACTIVE | REJECTED | ARCHIVED
    attribute :email,                :string
    attribute :countryCode,          :string    # ISO 3166-1 alpha-2
    attribute :imageUrl,             :string
    attribute :createdAt,            :datetime
    attribute :updatedAt,            :datetime
    attribute :customerDetails                  # polymorphic holder: individual/business details
    attribute :associatedEntities               # beneficial owners + control persons (businesses)
    attribute :addresses
    attribute :missingRequirements              # fields + docs still needed for verification
    attribute :accounts                         # populated when expand=accounts
    attribute :documents                        # populated when expand=documents
    attribute :treasury                         # populated when expand=treasury
    attribute :verificationSessions             # populated when expand=verificationSessions

    # Lazy association queries — each returns an Infinite::Query.
    has_many :transfers,    class_name: "Infinite::Transfer",   path: "/v1/customers/{id}/transfers"
    has_many :fixed_routes, class_name: "Infinite::FixedRoute", path: "/v1/customers/{id}/fixed-routes"
    has_many :customer_accounts, class_name: "Infinite::Account",
                                 path: "/v1/accounts/customer/{id}"

    # POST /v1/customers/{id}/submit — DRAFT → PENDING review
    action :submit

    def self.create_individual(**attrs)
      response = Infinite.client.post("#{collection_path}/individuals", attrs, idempotent: true)
      new_from_api(response.data)
    end

    def self.create_individual!(**attrs)
      create_individual(**attrs)
    end

    def self.create_business(**attrs)
      response = Infinite.client.post("#{collection_path}/businesses", attrs, idempotent: true)
      new_from_api(response.data)
    end

    def self.create_business!(**attrs)
      create_business(**attrs)
    end

    # GET /v1/customers/{id}/compliance
    def compliance
      Infinite.client.get("#{self.class.member_path(id)}/compliance").data
    end

    # GET /v1/customers/{id}/treasury
    def treasury_balances
      Infinite.client.get("#{self.class.member_path(id)}/treasury").data
    end

    # GET /v1/customers/{id}/unmatched-deposits
    def unmatched_deposits
      Infinite.client.get("#{self.class.member_path(id)}/unmatched-deposits").data
    end

    # POST /v1/customers/{id}/verification/individual
    def save_individual_verification(**payload)
      Infinite.client.post("#{self.class.member_path(id)}/verification/individual", payload).data
    end

    # POST /v1/customers/{id}/verification/business
    def save_business_verification(**payload)
      Infinite.client.post("#{self.class.member_path(id)}/verification/business", payload).data
    end

    # DELETE /v1/customers/{id} — archives (not hard-delete).
    def archive!
      destroy
    end

    # --- Associated entities (customers can have child individuals/businesses) ---

    def create_associated_individual(**attrs)
      Infinite.client.post(
        "#{self.class.member_path(id)}/associated_individuals", attrs, idempotent: true
      ).data
    end

    def create_associated_business(**attrs)
      Infinite.client.post(
        "#{self.class.member_path(id)}/associated_businesses", attrs, idempotent: true
      ).data
    end

    def associated_entity(entity_id)
      Infinite.client.get("#{self.class.member_path(id)}/associated_entities/#{entity_id}").data
    end

    def update_associated_entity(entity_id, **attrs)
      Infinite.client.patch("#{self.class.member_path(id)}/associated_entities/#{entity_id}", attrs).data
    end

    def delete_associated_entity(entity_id)
      Infinite.client.delete("#{self.class.member_path(id)}/associated_entities/#{entity_id}")
      true
    end

    def generate_verification_link(entity_id)
      Infinite.client.post(
        "#{self.class.member_path(id)}/associated_entities/#{entity_id}/verification-link"
      ).data
    end
  end
end
