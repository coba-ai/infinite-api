# frozen_string_literal: true

require "rails/railtie" unless defined?(Rails::Railtie)

module Infinite
  # Rails integration for the +infinite+ gem.
  #
  # Loading: +require "infinite"+ inside a Rails app (via the Gemfile) will
  # trigger this Railtie automatically.
  #
  # Explicit-only configuration: the Railtie does NOT auto-populate
  # +Infinite.config.access_token+ from credentials or ENV. Apps must call
  # +Infinite.configure { |c| c.access_token = ... }+ themselves, typically
  # in +config/initializers/infinite.rb+. Use +rails g infinite:install+ to
  # scaffold that file.
  #
  # Logging: when +Infinite.config.logger+ is unset, it defaults to
  # +Rails.logger+ on boot.
  class Railtie < ::Rails::Railtie
    initializer "infinite.default_logger" do
      Infinite.config.logger ||= ::Rails.logger if defined?(::Rails) && ::Rails.respond_to?(:logger)
    end

    # Subscribe to SDK request notifications in development for visibility
    # ("[infinite] GET /v1/customers → 200 in 123ms"). Silent in production.
    initializer "infinite.dev_log_subscriber" do
      next unless ::Rails.env.development?

      ActiveSupport::Notifications.subscribe(Client::INSTRUMENTATION_KEY) do |_name, _start, _finish, _id, payload|
        status = payload[:status]
        ms     = (payload[:duration] * 1000).round(1)
        ::Rails.logger.debug(
          "[infinite] #{payload[:method].to_s.upcase.ljust(6)} #{payload[:path]} → #{status} in #{ms}ms"
        )
      end
    end

    generators do
      require_relative "generators/install/install_generator"
    end
  end
end
