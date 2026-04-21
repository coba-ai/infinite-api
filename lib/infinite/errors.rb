# frozen_string_literal: true

module Infinite
  # Base error for the SDK. Every error raised by the gem inherits from this.
  class Error < StandardError; end

  # Raised when the SDK is misconfigured (missing token, bad env, etc.).
  class ConfigurationError < Error; end

  # Raised for network-level failures (DNS, TCP, TLS, timeouts).
  class ConnectionError < Error; end

  # Raised when a sandbox-only operation is attempted against production.
  class SandboxOnly < Error; end

  # Raised when an operation is not supported by a given resource
  # (e.g. .find on a singleton, .count on a cursor-paginated list without
  # explicit walk).
  class NotSupported < Error; end

  # Base class for every API-returned error (HTTP 4xx/5xx).
  class APIError < Error
    attr_reader :status, :error_type, :details, :request_id, :body, :response

    def initialize(message = nil, status: nil, error_type: nil, details: nil,
                   request_id: nil, body: nil, response: nil)
      @status     = status
      @error_type = error_type
      @details    = details || []
      @request_id = request_id
      @body       = body
      @response   = response
      super(message || default_message)
    end

    # Maps validation details to a {field => message} hash (first message wins per field).
    # Returns {} for non-validation errors.
    def errors_by_field
      details.each_with_object({}) do |d, acc|
        field = d["field"] || d[:field]
        msg   = d["message"] || d[:message]
        acc[field.to_s] ||= msg if field
      end
    end

    private

    def default_message
      parts = [error_type || self.class.name.split("::").last, status ? "(#{status})" : nil].compact
      parts << "— request_id=#{request_id}" if request_id
      parts.join(" ")
    end
  end

  class BadRequest        < APIError; end
  class Unauthorized      < APIError; end
  class Forbidden         < APIError; end
  class NotFound          < APIError; end
  class Conflict          < APIError; end
  class ValidationError   < APIError; end
  class ServerError       < APIError; end
  class BadGateway        < APIError; end
  class ServiceUnavailable < APIError; end
  class GatewayTimeout < APIError; end

  class RateLimited < APIError
    # Seconds to wait before retrying, parsed from Retry-After header.
    # @return [Integer, nil]
    def retry_after
      raw = response.respond_to?(:headers) ? response.headers["retry-after"] : nil
      raw&.to_i
    end
  end

  # Maps HTTP status codes to typed error classes.
  STATUS_ERRORS = {
    400 => BadRequest,
    401 => Unauthorized,
    403 => Forbidden,
    404 => NotFound,
    409 => Conflict,
    422 => ValidationError,
    429 => RateLimited,
    500 => ServerError,
    502 => BadGateway,
    503 => ServiceUnavailable,
    504 => GatewayTimeout
  }.freeze
end
