# frozen_string_literal: true

RSpec.describe Infinite::Customer do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe ".create_individual" do
    it "POSTs to /v1/customers/individuals and returns a persisted record" do
      stub_request(:post, "#{sandbox}/v1/customers/individuals")
        .with(body: hash_including("firstName" => "Ada", "email" => "ada@x.io"))
        .to_return(
          status: 201,
          body: {
            data: {
              id: "cus_1", type: "INDIVIDUAL", status: "DRAFT",
              firstName: "Ada", email: "ada@x.io"
            }
          }.to_json,
          headers: { "Content-Type" => "application/json" }
        )

      customer = described_class.create_individual(firstName: "Ada", email: "ada@x.io")
      expect(customer).to be_persisted
      expect(customer.id).to eq("cus_1")
      expect(customer.type).to eq("INDIVIDUAL")
    end
  end

  describe ".create_business" do
    it "POSTs to /v1/customers/businesses" do
      stub = stub_request(:post, "#{sandbox}/v1/customers/businesses")
             .with(body: hash_including("legalName" => "Acme"))
             .to_return(status: 201, body: '{"data":{"id":"cus_2","legalName":"Acme"}}',
                        headers: { "Content-Type" => "application/json" })

      described_class.create_business(legalName: "Acme")
      expect(stub).to have_been_requested
    end
  end

  describe "#submit!" do
    it "POSTs to /v1/customers/{id}/submit" do
      stub_request(:get, "#{sandbox}/v1/customers/cus_1").to_return(
        status: 200, body: '{"data":{"id":"cus_1","status":"DRAFT"}}',
        headers: { "Content-Type" => "application/json" }
      )
      customer = described_class.find("cus_1")

      submit = stub_request(:post, "#{sandbox}/v1/customers/cus_1/submit")
               .to_return(status: 200, body: '{"data":{"id":"cus_1","status":"PENDING"}}',
                          headers: { "Content-Type" => "application/json" })

      customer.submit!
      expect(submit).to have_been_requested
      expect(customer.status).to eq("PENDING")
    end
  end

  describe "has_many :transfers" do
    it "returns a Query scoped to /v1/customers/{id}/transfers" do
      stub_request(:get, "#{sandbox}/v1/customers/cus_1").to_return(
        status: 200, body: '{"data":{"id":"cus_1"}}',
        headers: { "Content-Type" => "application/json" }
      )
      customer = described_class.find("cus_1")

      stub_request(:get, "#{sandbox}/v1/customers/cus_1/transfers")
        .with(query: { "status" => "PROCESSING" })
        .to_return(status: 200, body: { data: [{ id: "txn_1", status: "PROCESSING" }] }.to_json,
                   headers: { "Content-Type" => "application/json" })

      scope = customer.transfers
      expect(scope).to be_a(Infinite::Query)

      transfers = scope.where(status: "PROCESSING").to_a
      expect(transfers.size).to eq(1)
      expect(transfers.first).to be_a(Infinite::Transfer)
      expect(transfers.first.id).to eq("txn_1")
    end
  end

  describe "#archive!" do
    it "DELETEs /v1/customers/{id}" do
      stub_request(:get, "#{sandbox}/v1/customers/cus_1").to_return(
        status: 200, body: '{"data":{"id":"cus_1"}}',
        headers: { "Content-Type" => "application/json" }
      )
      customer = described_class.find("cus_1")

      delete = stub_request(:delete, "#{sandbox}/v1/customers/cus_1")
               .to_return(status: 204, headers: { "Content-Type" => "application/json" })

      customer.archive!
      expect(delete).to have_been_requested
      expect(customer).not_to be_persisted
    end
  end
end
