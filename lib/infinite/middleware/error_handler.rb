# frozen_string_literal: true

module Infinite
  module Middleware
    # Converts HTTP 4xx/5xx responses into typed Infinite errors.
    # Runs after JSON parsing so +env.body+ is a Hash.
    class ErrorHandler < Faraday::Middleware
      def on_complete(env)
        return if env.status < 400

        body  = env.body.is_a?(Hash) ? env.body : {}
        klass = STATUS_ERRORS[env.status] || APIError

        raise klass.new(
          body["message"] || body[:message],
          status: env.status,
          error_type: body["error"] || body[:error],
          details: body["details"] || body[:details] || [],
          request_id: body["requestId"] || body[:requestId] || env.response_headers["x-request-id"],
          body: body,
          response: env
        )
      end
    end
  end
end
