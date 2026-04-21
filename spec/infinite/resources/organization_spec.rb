# frozen_string_literal: true

RSpec.describe Infinite::Organization do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe ".current" do
    it "GETs /v1/organizations/current" do
      stub_request(:get, "#{sandbox}/v1/organizations/current").to_return(
        status: 200,
        body: '{"data":{"id":"org_1","name":"Acme","status":"ACTIVE"}}',
        headers: { "Content-Type" => "application/json" }
      )

      org = described_class.current
      expect(org).to be_persisted
      expect(org.id).to eq("org_1")
      expect(org.name).to eq("Acme")
    end
  end

  describe "#update" do
    it "PATCHes /v1/organizations/current with only changed attributes" do
      stub_request(:get, "#{sandbox}/v1/organizations/current").to_return(
        status: 200, body: '{"data":{"id":"org_1","name":"Acme"}}',
        headers: { "Content-Type" => "application/json" }
      )
      org = described_class.current

      patch = stub_request(:patch, "#{sandbox}/v1/organizations/current")
              .with(body: { "name" => "Acme Inc" })
              .to_return(status: 200, body: '{"data":{"id":"org_1","name":"Acme Inc"}}',
                         headers: { "Content-Type" => "application/json" })

      expect(org.update(name: "Acme Inc")).to be true
      expect(patch).to have_been_requested
    end
  end

  describe "create/destroy are disabled" do
    it "raises on .create" do
      expect { described_class.create(name: "x") }.to raise_error(Infinite::Error, /does not support create/)
    end
  end

  describe Infinite::Organization::Configuration do
    it "uses PUT for updates" do
      stub_request(:get, "#{sandbox}/v1/organizations/current/config").to_return(
        status: 200,
        body: '{"data":{"feePayoutAddresses":{"ethereum":"0xabc"},"refundAddresses":{"bitcoin":"bc1..."}}}',
        headers: { "Content-Type" => "application/json" }
      )
      cfg = described_class.current

      put = stub_request(:put, "#{sandbox}/v1/organizations/current/config")
            .with(body: hash_including("feePayoutAddresses" => { "ethereum" => "0xdef" }))
            .to_return(status: 200, body: '{"data":{}}',
                       headers: { "Content-Type" => "application/json" })

      cfg.update(feePayoutAddresses: { "ethereum" => "0xdef" })
      expect(put).to have_been_requested
    end
  end
end
