# frozen_string_literal: true

RSpec.describe Infinite::Webhook::Endpoint do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe "collection_path" do
    it "uses /v1/webhooks/endpoints (not /v1/webhooks)" do
      expect(described_class.collection_path).to eq("/v1/webhooks/endpoints")
    end
  end

  describe "#save on update" do
    it "uses PUT and sends the full updatable_attributes body (not just the dirty field)" do
      stub_request(:get, "#{sandbox}/v1/webhooks/endpoints/wh_1").to_return(
        status: 200,
        body: {
          id: "wh_1",
          url: "https://x.test/hook",
          description: "orig",
          filterTypes: ["transfer.created"],
          metadata: {},
          disabled: false
        }.to_json,
        headers: { "Content-Type" => "application/json" }
      )
      endpoint = described_class.find("wh_1")

      # The PUT body must include url/description/filterTypes/metadata but
      # NOT disabled or id (per live-sandbox verification 2026-04-21: PUT
      # with a partial body returns 400 "Failed to update webhook endpoint";
      # PUT with `disabled` returns 400 "property disabled should not exist").
      put = stub_request(:put, "#{sandbox}/v1/webhooks/endpoints/wh_1")
            .with do |req|
              body = JSON.parse(req.body)
              body.keys.sort == %w[description filterTypes metadata url] &&
                body["description"] == "updated"
            end
            .to_return(status: 200, body: '{"id":"wh_1","url":"https://x.test/hook","description":"updated"}',
                       headers: { "Content-Type" => "application/json" })

      endpoint.update(description: "updated")
      expect(put).to have_been_requested
    end
  end

  describe "DELETE requests (no body)" do
    it "does not send Content-Type: application/json on an empty-body DELETE" do
      stub_request(:get, "#{sandbox}/v1/webhooks/endpoints/wh_1").to_return(
        status: 200, body: '{"id":"wh_1"}',
        headers: { "Content-Type" => "application/json" }
      )
      endpoint = described_class.find("wh_1")

      # Verified against the live sandbox: the API rejects empty-body requests
      # carrying Content-Type: application/json with 400 "Body cannot be
      # empty when content-type is set".
      delete = stub_request(:delete, "#{sandbox}/v1/webhooks/endpoints/wh_1")
               .with { |req| !req.headers["Content-Type"].to_s.include?("application/json") }
               .to_return(status: 204, body: "")

      endpoint.destroy
      expect(delete).to have_been_requested
    end
  end
end
