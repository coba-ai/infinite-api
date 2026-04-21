# frozen_string_literal: true

require "zeitwerk"
require "faraday"
require "faraday/retry"
require "active_model"
require "active_support/core_ext/hash/indifferent_access"
require "active_support/core_ext/string/inflections"
require "active_support/notifications"
require "securerandom"
require "openssl"
require "net/http"
require "json"
require "uri"
require "set"

loader = Zeitwerk::Loader.for_gem
loader.inflector.inflect("version" => "VERSION")
# Files under lib/infinite/resources/*.rb define Infinite::<ResourceName> directly
# (not Infinite::Resources::<ResourceName>), so collapse that directory.
loader.collapse("#{__dir__}/infinite/resources")
# The install generator is Rails-only and loaded by the Railtie on demand.
loader.ignore("#{__dir__}/infinite/generators")
# errors.rb defines many sibling error classes in one file (common Ruby idiom,
# but not Zeitwerk's one-constant-per-file rule). Load it eagerly and skip
# autoloading.
loader.ignore("#{__dir__}/infinite/errors.rb")
# Railtie gets loaded explicitly further down when Rails is present.
loader.ignore("#{__dir__}/infinite/railtie.rb")
loader.setup

require_relative "infinite/errors"
require "infinite/railtie" if defined?(Rails::Railtie)

# Infinite — Ruby SDK for the Infinite API.
#
# Primary entry points:
#   Infinite.configure { |c| c.access_token = "..." ; c.environment = :sandbox }
#   Infinite::Customer.find("cus_abc123")
#   Infinite.with(access_token: other_token) { ... }
module Infinite
  class << self
    # @return [Infinite::Configuration] the global configuration singleton.
    def config
      @config ||= Configuration.new
    end

    # Yields the configuration for block-based setup.
    #   Infinite.configure do |c|
    #     c.access_token = ENV["INFINITE_ACCESS_TOKEN"]
    #     c.environment  = :production
    #   end
    def configure
      yield config
      config
    end

    # Resets global configuration. Primarily for tests.
    def reset!
      @config = Configuration.new
      Thread.current[:infinite_overrides] = nil
    end

    # Pushes thread-local overrides for the duration of the block.
    # Useful for per-request token swaps in multi-tenant apps.
    #
    #   Infinite.with(access_token: tenant.api_key) do
    #     Infinite::Customer.find(id)
    #   end
    def with(**overrides)
      previous = Thread.current[:infinite_overrides] || {}
      Thread.current[:infinite_overrides] = previous.merge(overrides)
      yield
    ensure
      Thread.current[:infinite_overrides] = previous
    end

    # Returns the thread-local value for +key+, or nil.
    def current_override(key)
      (Thread.current[:infinite_overrides] || {})[key]
    end

    # Returns an effective Configuration merging the global config with any
    # thread-local overrides pushed via {#with}.
    def effective_config
      overrides = Thread.current[:infinite_overrides] || {}
      return config if overrides.empty?

      config.merge(overrides)
    end

    # Returns a Client bound to the current effective config.
    # Cheap to construct — callers may memoize if they want.
    def client
      Client.new(config: effective_config)
    end

    # Liveness check. Does not require authentication.
    # @return [Boolean]
    def healthy?
      unauthenticated_client.get("/health")
      true
    rescue Infinite::Error
      false
    end

    # @api private
    def unauthenticated_client
      Client.new(config: effective_config, authenticate: false)
    end
  end
end
