# frozen_string_literal: true

RSpec.describe Infinite::Verification do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe ".initiate" do
    it "POSTs to /v1/verification/initiate" do
      stub = stub_request(:post, "#{sandbox}/v1/verification/initiate")
             .with(body: hash_including("customerId" => "cus_1"))
             .to_return(
               status: 200,
               body: '{"data":{"sessionId":"ses_1","link":"https://kyc.test/ses_1"}}',
               headers: { "Content-Type" => "application/json" }
             )

      result = described_class.initiate(customerId: "cus_1")
      expect(stub).to have_been_requested
      expect(result["sessionId"]).to eq("ses_1")
    end
  end

  describe ".customer_status" do
    it "GETs /v1/verification/customers/{customerId}" do
      stub_request(:get, "#{sandbox}/v1/verification/customers/cus_1")
        .to_return(status: 200, body: '{"data":{"status":"ACTIVE"}}',
                   headers: { "Content-Type" => "application/json" })

      expect(described_class.customer_status("cus_1")).to eq("status" => "ACTIVE")
    end
  end
end
