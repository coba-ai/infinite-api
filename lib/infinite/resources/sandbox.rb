# frozen_string_literal: true

module Infinite
  # Sandbox-only test helpers.
  # All methods raise {Infinite::SandboxOnly} if called against a non-sandbox environment
  # (detected via config.environment and base URL).
  #
  # API docs: https://docs.infinite.dev/api-reference/sandbox/set-customer-verification-status.md
  module Sandbox
    module_function

    # PUT /v1/sandbox/customers/{id}/status
    def set_customer_status(customer_id, status)
      ensure_sandbox!
      Infinite.client.put("/v1/sandbox/customers/#{customer_id}/status", { status: status }).data
    end

    # POST /v1/sandbox/accounts/{id}/fund-in
    def simulate_account_funding(account_id, **params)
      ensure_sandbox!
      Infinite.client.post("/v1/sandbox/accounts/#{account_id}/fund-in", params, idempotent: false).data
    end

    # POST /v1/sandbox/transfers/{id}/simulate
    def simulate_transfer_lifecycle(transfer_id, **params)
      ensure_sandbox!
      Infinite.client.post("/v1/sandbox/transfers/#{transfer_id}/simulate", params, idempotent: false).data
    end

    # PUT /v1/sandbox/transfers/{transferId}/legs/{legId}/status
    def set_transfer_leg_status(transfer_id:, leg_id:, status:)
      ensure_sandbox!
      Infinite.client.put(
        "/v1/sandbox/transfers/#{transfer_id}/legs/#{leg_id}/status",
        { status: status }
      ).data
    end

    def ensure_sandbox!
      config = Infinite.effective_config
      return if config.environment == :sandbox
      return if config.effective_base_url.include?("sandbox")

      raise SandboxOnly,
            "Infinite::Sandbox methods are only available in the sandbox environment " \
            "(current: #{config.environment}, base_url=#{config.effective_base_url})"
    end
  end
end
