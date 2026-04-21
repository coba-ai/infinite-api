# frozen_string_literal: true

RSpec.describe Infinite::Sandbox do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe ".set_customer_status" do
    it "PUTs /v1/sandbox/customers/{id}/status" do
      stub = stub_request(:put, "#{sandbox}/v1/sandbox/customers/cus_1/status")
             .with(body: { "status" => "ACTIVE" })
             .to_return(status: 200, body: '{"data":{"id":"cus_1","status":"ACTIVE"}}',
                        headers: { "Content-Type" => "application/json" })

      described_class.set_customer_status("cus_1", "ACTIVE")
      expect(stub).to have_been_requested
    end
  end

  describe ".simulate_transfer_lifecycle" do
    it "POSTs /v1/sandbox/transfers/{id}/simulate" do
      stub = stub_request(:post, "#{sandbox}/v1/sandbox/transfers/txn_1/simulate")
             .with(body: hash_including("stage" => "processing"))
             .to_return(status: 200, body: '{"data":{}}',
                        headers: { "Content-Type" => "application/json" })

      described_class.simulate_transfer_lifecycle("txn_1", stage: "processing")
      expect(stub).to have_been_requested
    end
  end

  describe ".ensure_sandbox!" do
    it "raises SandboxOnly when environment is :production" do
      Infinite.configure { |c| c.environment = :production }

      expect { described_class.ensure_sandbox! }.to raise_error(Infinite::SandboxOnly, /sandbox environment/)
    end

    it "does not raise on :sandbox" do
      expect { described_class.ensure_sandbox! }.not_to raise_error
    end
  end
end
