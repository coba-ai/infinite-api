# frozen_string_literal: true

module Infinite
  # Builds the Faraday connection with the SDK's middleware stack.
  # One instance is created per Client; the middleware stack resolves the
  # current Infinite config on each request so thread-local overrides
  # from {Infinite.with} take effect without rebuilding.
  class Connection
    RETRY_STATUSES = [429, 502, 503, 504].freeze
    RETRY_METHODS  = %i[get head options put delete post patch].freeze

    def self.build(config, authenticate: true)
      Faraday.new(url: config.effective_base_url) do |f|
        f.headers["Accept"]     = "application/json"
        f.headers["User-Agent"] = config.user_agent if config.user_agent
        # NOTE: +f.request :json+ sets Content-Type only when there's a body
        # to encode. Don't set it globally — the API rejects
        # "Content-Type: application/json" on empty-body requests (e.g. DELETE)
        # with HTTP 400 "Body cannot be empty when content-type is set".

        f.request :json

        f.use Middleware::Authentication, -> { Infinite.effective_config } if authenticate

        # faraday-retry 2.x automatically honors the Retry-After header on
        # any status in retry_statuses (429 / 503), falling back to
        # backoff_factor * interval when the header is absent.
        f.request :retry,
                  max: config.retries,
                  interval: 0.5,
                  interval_randomness: 0.25, # jitter to avoid thundering-herd retries
                  retry_statuses: RETRY_STATUSES,
                  methods: RETRY_METHODS,
                  backoff_factor: 2,
                  exceptions: [Faraday::ConnectionFailed, Faraday::TimeoutError]

        # Order matters: Faraday runs response handlers in reverse DSL order.
        # We want the JSON parser to run BEFORE ErrorHandler on the response
        # path, so ErrorHandler sees a parsed Hash body. That means the parser
        # must be listed AFTER ErrorHandler here.
        f.use Middleware::ErrorHandler

        f.response :json, content_type: /\bjson/, parser_options: { symbolize_names: false }

        f.response :logger, config.logger if config.logger

        f.options.timeout      = config.timeout
        f.options.open_timeout = config.open_timeout

        f.adapter Faraday.default_adapter
      end
    end
  end
end
