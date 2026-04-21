# frozen_string_literal: true

module Infinite
  # Webhooks — outbound event delivery.
  # API exposes endpoint CRUD at /v1/webhooks/endpoints (not /v1/webhooks).
  # Update uses PUT (not PATCH, unlike the rest of the API).
  #
  # API docs: https://docs.infinite.dev/api-reference/webhooks/create-a-new-webhook-endpoint.md
  module Webhook
    # Infinite::Webhook.verify! — HMAC signature verification for inbound
    # webhook deliveries. Compares the X-Provider-Signature header against
    # an HMAC-SHA256 of the raw payload signed with the endpoint's secret.
    #
    # Usage (Rails controller):
    #   Infinite::Webhook.verify!(
    #     payload:   request.raw_post,
    #     signature: request.headers["X-Provider-Signature"],
    #     secret:    Rails.application.credentials.dig(:infinite, :webhook_secret)
    #   )
    #
    # Raises Infinite::Webhook::InvalidSignature if verification fails.
    # Returns true on success.
    class InvalidSignature < Infinite::Error; end

    def self.verify!(payload:, signature:, secret:)
      raise InvalidSignature, "signature header is missing"    if signature.to_s.empty?
      raise InvalidSignature, "secret is missing"              if secret.to_s.empty?
      raise InvalidSignature, "payload is empty"               if payload.to_s.empty?

      expected = OpenSSL::HMAC.hexdigest("SHA256", secret, payload.to_s)
      # Strip optional algorithm prefix (e.g. "sha256=...") to tolerate format variation.
      provided = signature.to_s.sub(/\Asha256=/i, "")

      raise InvalidSignature, "signature mismatch" unless secure_equal?(expected, provided)

      true
    end

    # Constant-time comparison to avoid timing side-channels.
    # OpenSSL.fixed_length_secure_compare is stdlib since Ruby 2.7; falls back
    # on a manual implementation to be safe.
    def self.secure_equal?(a, b)
      return false if a.bytesize != b.bytesize

      if OpenSSL.respond_to?(:fixed_length_secure_compare)
        OpenSSL.fixed_length_secure_compare(a, b)
      else
        result = 0
        a.bytes.zip(b.bytes) { |x, y| result |= x ^ y }
        result.zero?
      end
    end
    private_class_method :secure_equal?

    # A webhook endpoint registered with the Infinite API.
    class Endpoint < Base
      collection_path "/v1/webhooks/endpoints"
      update_verb :put
      # UpdateEndpointDto on the API side accepts only these four fields —
      # NOT +disabled+, +createdAt+, +updatedAt+, +id+, or +secret+, even
      # though they appear in the response. PUT here means full replacement
      # of the updatable subset.
      updatable_attributes :url, :description, :filterTypes, :metadata

      # Attributes synced from openapi_production.json — 8 fields.
      attribute :id,          :string
      attribute :url,         :string
      attribute :description, :string
      attribute :filterTypes # array of event types delivered to this endpoint
      attribute :disabled,    :boolean
      attribute :createdAt,   :string
      attribute :updatedAt,   :string
      attribute :metadata
      # secret is returned only on create — preserved as an attribute for that payload.
      attribute :secret, :string
    end
  end
end
