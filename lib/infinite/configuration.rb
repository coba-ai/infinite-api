# frozen_string_literal: true

module Infinite
  # Runtime configuration for the SDK.
  # Accessed via {Infinite.config} and set through {Infinite.configure}.
  class Configuration
    SANDBOX_URL    = "https://sandbox.api.infinite.dev"
    PRODUCTION_URL = "https://api.infinite.dev"

    # @!attribute access_token
    #   @return [String] Bearer token (e.g. "sk_live_...", "sk_sandbox_...")
    # @!attribute environment
    #   @return [Symbol] :sandbox or :production (drives default base_url)
    # @!attribute base_url
    #   @return [String] full base URL. Overrides +environment+ when set.
    # @!attribute timeout
    #   @return [Integer] request timeout in seconds
    # @!attribute open_timeout
    #   @return [Integer] connection open timeout in seconds
    # @!attribute retries
    #   @return [Integer] number of retry attempts for idempotent requests on 429/5xx
    # @!attribute logger
    #   @return [Logger, nil]
    # @!attribute user_agent
    #   @return [String]
    # @!attribute dev_org_id
    #   @return [String, nil] optional x-dev-org-id header for development/impersonation
    # @!attribute auto_idempotency_key
    #   @return [Boolean] auto-generate Idempotency-Key on POST (default true)
    attr_accessor :access_token, :environment, :base_url, :timeout, :open_timeout,
                  :retries, :logger, :user_agent, :dev_org_id, :auto_idempotency_key

    def initialize
      @environment          = :production
      @base_url             = nil
      @timeout              = 30
      @open_timeout         = 10
      @retries              = 2
      @user_agent           = "infinite-ruby/#{Infinite::VERSION}"
      @dev_org_id           = nil
      @logger               = nil
      @auto_idempotency_key = true
    end

    # Resolves the HTTP base URL. Explicit +base_url+ wins; otherwise
    # derived from +environment+.
    def effective_base_url
      return base_url if base_url && !base_url.to_s.empty?

      environment == :sandbox ? SANDBOX_URL : PRODUCTION_URL
    end

    # Raise if required fields are missing. Called lazily before HTTP.
    def validate!
      if access_token.nil? || access_token.to_s.strip.empty?
        raise ConfigurationError,
              "Infinite.config.access_token is not set. Configure with " \
              "Infinite.configure { |c| c.access_token = ENV['INFINITE_ACCESS_TOKEN'] }"
      end
      unless %i[sandbox production].include?(environment)
        raise ConfigurationError, "environment must be :sandbox or :production, got #{environment.inspect}"
      end

      true
    end

    # Returns a new Configuration with thread-local overrides applied.
    # Non-settable keys in +overrides+ are ignored.
    def merge(overrides)
      dup.tap do |c|
        overrides.each do |key, value|
          setter = "#{key}="
          c.public_send(setter, value) if c.respond_to?(setter)
        end
      end
    end
  end
end
