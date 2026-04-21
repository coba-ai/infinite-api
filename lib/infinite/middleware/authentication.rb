# frozen_string_literal: true

module Infinite
  module Middleware
    # Faraday middleware that injects the current Infinite access token,
    # user-agent, and optional dev_org_id header on each outgoing request.
    #
    # The config is resolved lazily per-request via +config_resolver+ so that
    # thread-local overrides pushed with {Infinite.with} take effect without
    # rebuilding the Faraday connection.
    class Authentication < Faraday::Middleware
      def initialize(app, config_resolver)
        super(app)
        @config_resolver = config_resolver
      end

      def call(env)
        config = @config_resolver.call
        if config.access_token && !config.access_token.to_s.strip.empty?
          env.request_headers["Authorization"] ||= "Bearer #{config.access_token}"
        end
        env.request_headers["x-dev-org-id"] ||= config.dev_org_id if config.dev_org_id
        env.request_headers["User-Agent"]   ||= config.user_agent if config.user_agent
        @app.call(env)
      end
    end
  end
end
