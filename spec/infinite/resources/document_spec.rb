# frozen_string_literal: true

RSpec.describe Infinite::Document do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe ".create_upload_request" do
    it "returns a Document with uploadUrl populated" do
      stub_request(:post, "#{sandbox}/v1/documents")
        .with(body: hash_including("customerId" => "cus_1", "documentType" => "PROOF_OF_ADDRESS"))
        .to_return(
          status: 201,
          body: {
            data: {
              id: "doc_1", customerId: "cus_1", documentType: "PROOF_OF_ADDRESS",
              status: "PENDING_UPLOAD",
              uploadUrl: "https://s3.test/bucket/doc_1?sig=abc"
            }
          }.to_json,
          headers: { "Content-Type" => "application/json" }
        )

      doc = described_class.create_upload_request(customerId: "cus_1", documentType: "PROOF_OF_ADDRESS")
      expect(doc.uploadUrl).to eq("https://s3.test/bucket/doc_1?sig=abc")
    end
  end

  describe "#upload!" do
    let(:signed_url) { "https://s3.test/bucket/doc_1?sig=abc" }
    let(:document) do
      stub_request(:post, "#{sandbox}/v1/documents")
        .to_return(
          status: 201,
          body: {
            data: { id: "doc_1", customerId: "cus_1", uploadUrl: signed_url, contentType: "image/png" }
          }.to_json,
          headers: { "Content-Type" => "application/json" }
        )
      described_class.create_upload_request(customerId: "cus_1")
    end

    it "PUTs the bytes to uploadUrl and then POSTs /confirm" do
      put = stub_request(:put, signed_url)
            .with(
              body: "FAKEIMAGE",
              headers: { "Content-Type" => "image/png", "Content-Length" => "9" }
            )
            .to_return(status: 200, body: "")

      confirm = stub_request(:post, "#{sandbox}/v1/documents/doc_1/confirm")
                .to_return(status: 200, body: '{"data":{"id":"doc_1","status":"UPLOADED"}}',
                           headers: { "Content-Type" => "application/json" })

      document.upload!(StringIO.new("FAKEIMAGE"))

      expect(put).to have_been_requested
      expect(confirm).to have_been_requested
      expect(document.status).to eq("UPLOADED")
    end

    it "raises when called before create_upload_request (no uploadUrl)" do
      empty = described_class.new(id: "doc_x")
      expect { empty.upload!(StringIO.new("x")) }.to raise_error(Infinite::Error, /uploadUrl/)
    end

    it "raises ConnectionError on network failure during the PUT" do
      stub_request(:put, signed_url).to_raise(SocketError.new("nope"))

      expect { document.upload!(StringIO.new("x")) }.to raise_error(Infinite::ConnectionError, /nope/)
    end

    it "raises Infinite::Error when the signed URL returns a non-2xx status" do
      stub_request(:put, signed_url)
        .to_return(status: 403, body: "<Error><Code>AccessDenied</Code></Error>")

      expect { document.upload!(StringIO.new("x")) }
        .to raise_error(Infinite::Error, /HTTP 403/)
    end
  end
end
