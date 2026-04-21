# frozen_string_literal: true

module Infinite
  # Verification session management.
  # These endpoints don't fit an AR/CRUD pattern — expose as module methods.
  #
  # API docs:
  #   https://docs.infinite.dev/api-reference/verification/initiate-a-new-verification.md
  module Verification
    module_function

    # POST /v1/verification/initiate
    # @return [Hash] raw session payload (sessionId, link, expiresAt, ...)
    def initiate(**params)
      Infinite.client.post("/v1/verification/initiate", params, idempotent: true).data
    end

    # GET /v1/verification/sessions/{sessionId}/config
    def session_config(session_id)
      Infinite.client.get("/v1/verification/sessions/#{session_id}/config").data
    end

    # GET /v1/verification/customers/{customerId}
    def customer_status(customer_id)
      Infinite.client.get("/v1/verification/customers/#{customer_id}").data
    end
  end
end
