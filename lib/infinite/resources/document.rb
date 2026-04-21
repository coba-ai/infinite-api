# frozen_string_literal: true

module Infinite
  # A customer-scoped document (KYC, proof of address, transfer-related, etc.).
  # Three-step upload lifecycle:
  #   1. Document.create_upload_request(customerId:, documentType:, ...)
  #      → returns a Document whose `uploadUrl` is a signed URL
  #   2. PUT the file bytes to `uploadUrl` (use Document#upload! for the wiring)
  #   3. document.confirm! → tells the API the upload finished
  #
  # After the upload, +uploadUrl+ is no longer included in GET responses;
  # +downloadUrl+ is populated instead (signed, short-lived).
  #
  # API docs: https://docs.infinite.dev/api-reference/documents/create-document-upload-request.md
  class Document < Base
    collection_path "/v1/documents"
    disable :update # no PATCH — lifecycle is action-based

    # Attributes synced from openapi_production.json — 16 fields.
    attribute :id,                  :string
    attribute :organizationId,      :string
    attribute :customerId,          :string
    attribute :transferId,          :string
    attribute :documentType,        :string
    attribute :fileName,            :string
    attribute :contentType,         :string
    attribute :sizeBytes,           :float
    attribute :remarks,             :string
    attribute :fileHash,            :string    # SHA-256 of file content
    attribute :downloadUrl,         :string    # signed, short-lived (populated on GET after confirm)
    attribute :status,              :string
    attribute :createdAt,           :datetime
    attribute :uploadedAt,          :datetime
    attribute :associatedEntityId,  :string
    attribute :parsedContentUrl,    :string    # signed URL to parsed-markdown content
    # uploadUrl is returned only on the POST /v1/documents create response —
    # include it here so the value survives into the record returned by the
    # factory.
    attribute :uploadUrl,           :string

    # POST /v1/documents
    def self.create_upload_request(**attrs)
      create(**attrs)
    end

    # POST /v1/documents/{id}/confirm
    action :confirm

    # POST /v1/documents/{id}/archive
    action :archive

    # Archived documents cannot be un-archived; destroy is equivalent to archive.
    def destroy
      archive!
    end

    # Upload file bytes to the document's signed +uploadUrl+ and then
    # call {#confirm!} to mark the upload complete.
    #
    # Accepts an IO, a path String, or a Pathname. When given a path, the file
    # is opened in binary mode and closed automatically. When given an IO,
    # the caller remains responsible for closing it.
    #
    # The PUT request goes directly to the pre-signed storage URL (S3 / GCS /
    # equivalent) — no SDK auth header, no Infinite middleware. Only the
    # +Content-Type+ header is set; pass +content_type:+ to override (defaults
    # to +self.contentType+ or +"application/octet-stream"+).
    #
    # Returns self, reloaded from the confirm response.
    #
    # Raises:
    #   - {Infinite::Error} if +uploadUrl+ is not set (call
    #     {.create_upload_request} first)
    #   - {Infinite::ConnectionError} on network failure during the PUT
    #   - any {Infinite::APIError} raised by the subsequent +/confirm+ call
    def upload!(source, content_type: nil)
      raise Error, "Document has no uploadUrl — call create_upload_request first" \
        if uploadUrl.to_s.empty?

      io, to_close = coerce_to_io(source)
      begin
        put_to_signed_url(uploadUrl, io, content_type || contentType || "application/octet-stream")
      ensure
        to_close&.close
      end

      confirm!
      self
    end

    private

    def coerce_to_io(source)
      case source
      when IO, StringIO then [source, nil]
      when String, defined?(Pathname) && Pathname
        f = File.new(source.to_s, "rb")
        [f, f]
      else
        raise ArgumentError, "upload! expected IO or path-like, got #{source.class}"
      end
    end

    def put_to_signed_url(url, io, content_type)
      uri = URI.parse(url)
      io.rewind if io.respond_to?(:rewind)
      response = http_put(uri, build_put_request(uri, io, content_type))
      return if response.code.to_i.between?(200, 299)

      raise Infinite::Error,
            "Upload to signed URL failed: HTTP #{response.code} — #{response.body.to_s.slice(0, 200)}"
    rescue Errno::ECONNREFUSED, SocketError, Net::OpenTimeout, Net::ReadTimeout => e
      raise Infinite::ConnectionError, "Upload failed: #{e.class} — #{e.message}"
    end

    def build_put_request(uri, io, content_type)
      body = io.read
      req = Net::HTTP::Put.new(uri.request_uri)
      req["Content-Type"]   = content_type
      req["Content-Length"] = body.bytesize.to_s
      req.body = body
      req
    end

    def http_put(uri, request)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = (uri.scheme == "https")
      http.open_timeout = Infinite.effective_config.open_timeout
      http.read_timeout = Infinite.effective_config.timeout
      http.request(request)
    end
  end
end
