# frozen_string_literal: true

module Infinite
  # Thin HTTP wrapper over Faraday. One Client instance owns one Faraday
  # connection; thread-local overrides (from {Infinite.with}) flow through
  # the Authentication middleware on every request.
  class Client
    INSTRUMENTATION_KEY = "request.infinite"

    attr_reader :config

    def initialize(config: nil, authenticate: true)
      @config = config || Infinite.effective_config
      @config.validate! if authenticate
      @connection = Connection.build(@config, authenticate: authenticate)
    end

    def get(path, params = nil, headers: {})
      request(:get, path, params: params, headers: headers)
    end

    # +idempotent:+ controls whether an Idempotency-Key is auto-attached.
    # Default +true+ for create-shaped POSTs (top-level collection paths).
    # Pass +false+ for action-style POSTs like /submit, /cancel, /confirm
    # where an idempotency key is not meaningful.
    def post(path, body = nil, headers: {}, idempotent: true)
      request(:post, path, body: body, headers: headers, idempotent: idempotent)
    end

    def patch(path, body = nil, headers: {})
      request(:patch, path, body: body, headers: headers)
    end

    def put(path, body = nil, headers: {})
      request(:put, path, body: body, headers: headers)
    end

    def delete(path, params = nil, headers: {})
      request(:delete, path, params: params, headers: headers)
    end

    private

    def request(verb, path, params: nil, body: nil, headers: {}, idempotent: false)
      started = monotonic_now
      response = @connection.public_send(verb, path) do |req|
        req.params.update(stringify_params(params)) if params && !params.empty?
        req.body = body if body
        apply_headers(req, verb, headers, idempotent: idempotent)
      end
      instrument(verb, path, response.status, monotonic_now - started)
      Response.new(response)
    rescue Faraday::ConnectionFailed, Faraday::TimeoutError => e
      raise ConnectionError, "HTTP connection failure: #{e.class} — #{e.message}"
    end

    def apply_headers(req, verb, extra, idempotent: false)
      extra.each { |k, v| req.headers[k.to_s] = v.to_s }
      # Idempotency-Key: auto-attach only on create-shaped POSTs (idempotent: true).
      # Callers can override with a specific key via Infinite.with(idempotency_key:).
      return unless verb == :post && idempotent
      return unless @config.auto_idempotency_key
      return if req.headers["Idempotency-Key"]

      req.headers["Idempotency-Key"] = Infinite.current_override(:idempotency_key) || SecureRandom.uuid
    end

    def stringify_params(params)
      params.each_with_object({}) do |(k, v), h|
        h[k.to_s] = case v
                    when Array then v.join(",")
                    when true, false then v.to_s
                    else v
                    end
      end
    end

    def instrument(verb, path, status, duration_seconds)
      ActiveSupport::Notifications.instrument(
        INSTRUMENTATION_KEY,
        method: verb,
        path: path,
        status: status,
        duration: duration_seconds
      )
    end

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
