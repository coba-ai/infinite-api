# frozen_string_literal: true

module Infinite
  # Wraps a Faraday::Response and surfaces Infinite's response envelope.
  # API responses come in four shapes:
  #   - collection (offset):  { "data" => [...], "total" => N, "limit" => L, "offset" => O }
  #   - collection (cursor):  { "data" => [...], "has_more" => true, "page_next" => "...", "page_prev" => "..." }
  #   - single wrapped:       { "data" => {...}, "meta" => {...} }
  #   - single raw:           { ...resource hash... }
  class Response
    PAGINATION_KEYS = %w[total limit offset has_more page_size page_next page_prev].freeze

    attr_reader :faraday_response

    def initialize(faraday_response)
      @faraday_response = faraday_response
    end

    def status
      faraday_response.status
    end

    def headers
      faraday_response.headers
    end

    # Raw parsed body (Hash or Array).
    def body
      faraday_response.body
    end

    # Returns the unwrapped data portion.
    # - If body is a Hash with a "data" key → body["data"]
    # - Otherwise → body as-is
    def data
      raw = body
      return nil if raw.nil?
      return raw["data"] if raw.is_a?(Hash) && raw.key?("data")

      raw
    end

    # Returns pagination metadata as a Hash.
    def meta
      return {} unless body.is_a?(Hash)

      body.slice(*PAGINATION_KEYS).merge(body["meta"] || {})
    end

    # @return [:offset, :cursor, nil]
    def pagination_mode
      return nil unless body.is_a?(Hash)
      return :cursor if body.key?("has_more") || body.key?("page_next")
      return :offset if body.key?("offset") && body.key?("total")

      nil
    end

    def paginated?
      !pagination_mode.nil?
    end

    def request_id
      headers["x-request-id"] || (body.is_a?(Hash) ? body["requestId"] : nil)
    end
  end
end
