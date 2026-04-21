# frozen_string_literal: true

module Infinite
  # Lazy, chainable query builder — the SDK's equivalent of ActiveRecord::Relation.
  # Terminal methods (+each+, +to_a+, +first+, +count+) trigger the HTTP request.
  # Chain methods (+where+, +order+, +limit+, +expand+) return new Query objects.
  class Query
    include Enumerable

    DEFAULT_COLLECTION_WARN_THRESHOLD = 500

    def initialize(klass, params: {}, collection_path: nil)
      @klass           = klass
      @params          = params
      @collection_path = collection_path || klass.collection_path
    end

    def where(**conditions)
      chain(@params.merge(conditions))
    end

    # Accepts symbols, strings, or "-field" / "+field" for descending/ascending.
    #   Customer.order(:createdAt)       → sort=createdAt
    #   Customer.order("-createdAt")     → sort=-createdAt
    #   Customer.order(:status, "-createdAt") → sort=status,-createdAt
    def order(*fields)
      chain(@params.merge(sort: fields.join(",")))
    end

    def limit(n)
      chain(@params.merge(limit: Integer(n)))
    end

    def offset(n)
      chain(@params.merge(offset: Integer(n)))
    end

    # On the wire the API accepts +limit+ or +pageSize+ (camelCase) but
    # rejects +page_size+ — even though the response body and page_next URL
    # echo +page_size+. Verified against the live sandbox, 2026-04-21.
    # We normalize every client-side +.page_size(n)+ call to +limit+, which
    # both offset- and cursor-paginated endpoints accept identically.
    def page_size(n)
      chain(@params.merge(limit: Integer(n)))
    end

    def starting_after(id)
      chain(@params.merge(starting_after: id))
    end

    def expand(*assocs)
      chain(@params.merge(expand: assocs.flatten.join(",")))
    end

    def each(&block)
      return to_enum(:each) unless block_given?

      total_yielded = 0
      each_page do |records|
        records.each do |record|
          block.call(record)
          total_yielded += 1
        end
      end
      total_yielded
    end

    # Yields an Array of records per page.
    def each_page
      params = @params.dup
      seen   = 0
      loop do
        response = fetch(params)
        payload  = response.data || []
        records  = payload.is_a?(Array) ? payload.map { |h| @klass.new_from_api(h) } : []
        yield records
        seen += records.size
        warn_if_exceeds(seen)
        break unless records.any?
        break unless (params = next_page_params(params, response))
      end
    end

    def to_a
      results = []
      each { |r| results << r }
      results
    end

    def first
      probe = @params[:limit] ? @params : @params.merge(limit: 1, page_size: 1)
      response = fetch(probe)
      raw = response.data
      return nil unless raw.is_a?(Array) && raw.any?

      @klass.new_from_api(raw.first)
    end

    def count
      response = fetch(@params.merge(limit: 1))
      total = response.body.is_a?(Hash) ? response.body["total"] : nil
      return total if total.is_a?(Integer)

      # No `total` in the response means the endpoint is cursor-paginated
      # (e.g. /v1/transfers) and counting would walk every page. That's
      # almost never what the caller wants — refuse rather than firing
      # hundreds of requests silently.
      raise Infinite::NotSupported,
            "#{@klass} uses cursor pagination — .count would require walking " \
            "every page. Call .each_page { |page| ... } explicitly, or bound " \
            "with .limit(n) first."
    end

    def inspect
      "#<#{self.class} klass=#{@klass} params=#{@params.inspect}>"
    end

    private

    def chain(params)
      self.class.new(@klass, params: params, collection_path: @collection_path)
    end

    def fetch(params)
      Infinite.client.get(@collection_path, params)
    end

    def next_page_params(current, response)
      case response.pagination_mode
      when :offset
        limit  = (current[:limit] || response.body["limit"] || 50).to_i
        offset = (current[:offset] || 0).to_i
        total  = response.body["total"].to_i
        next_offset = offset + limit
        return nil if next_offset >= total

        current.merge(offset: next_offset, limit: limit)
      when :cursor
        next_url = response.body["page_next"]
        return nil if next_url.nil? || next_url.to_s.empty?

        # Parse the next-page URL the server hands back. Keep only the
        # +starting_after+ cursor; the server echoes +page_size+ in this URL
        # which it then rejects on submit (verified sandbox 2026-04-21), so
        # we rely on our original +limit+ to carry over.
        uri = URI.parse(next_url)
        url_params = URI.decode_www_form(uri.query || "").to_h.transform_keys(&:to_sym)
        cursor_only = url_params.slice(:starting_after, :ending_before)
        current.merge(cursor_only)
      end
    end

    def warn_if_exceeds(seen)
      return unless seen > DEFAULT_COLLECTION_WARN_THRESHOLD
      return unless Infinite.config.logger
      return if @warned

      Infinite.config.logger.warn(
        "[infinite] Query has walked > #{DEFAULT_COLLECTION_WARN_THRESHOLD} records without an explicit .limit — " \
        "consider bounding with .limit(n) or .each_page for large collections."
      )
      @warned = true
    end
  end
end
