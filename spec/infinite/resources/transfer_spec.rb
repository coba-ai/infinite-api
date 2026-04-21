# frozen_string_literal: true

RSpec.describe Infinite::Transfer do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe "actions" do
    before do
      stub_request(:get, "#{sandbox}/v1/transfers/txn_1").to_return(
        status: 200, body: '{"data":{"id":"txn_1","status":"DRAFT"}}',
        headers: { "Content-Type" => "application/json" }
      )
    end

    it "#submit! POSTs to /v1/transfers/{id}/submit" do
      stub = stub_request(:post, "#{sandbox}/v1/transfers/txn_1/submit")
             .to_return(status: 200, body: '{"data":{"id":"txn_1","status":"PROCESSING"}}',
                        headers: { "Content-Type" => "application/json" })

      described_class.find("txn_1").submit!
      expect(stub).to have_been_requested
    end

    it "#cancel! POSTs to /v1/transfers/{id}/cancel" do
      stub = stub_request(:post, "#{sandbox}/v1/transfers/txn_1/cancel")
             .to_return(status: 200, body: '{"data":{"id":"txn_1","status":"CANCELLED"}}',
                        headers: { "Content-Type" => "application/json" })

      described_class.find("txn_1").cancel!
      expect(stub).to have_been_requested
    end

    it "#fund_from_balance! uses PATCH (not POST) and hits fund-from-balance" do
      stub = stub_request(:patch, "#{sandbox}/v1/transfers/txn_1/fund-from-balance")
             .with(body: { "customerId" => "cus_1" })
             .to_return(status: 200, body: '{"data":{"id":"txn_1","status":"PROCESSING"}}',
                        headers: { "Content-Type" => "application/json" })

      described_class.find("txn_1").fund_from_balance!(customerId: "cus_1")
      expect(stub).to have_been_requested
    end
  end

  describe "cursor-paginated listing" do
    it "walks pages transparently via .each" do
      page_next = "https://sandbox.api.infinite.dev/v1/transfers?page_size=2&starting_after=txn_2"

      stub_request(:get, "#{sandbox}/v1/transfers")
        .with(query: { "limit" => "2" })
        .to_return(status: 200, body: {
          data: [{ id: "txn_1" }, { id: "txn_2" }],
          has_more: true, page_size: 2, page_next: page_next
        }.to_json, headers: { "Content-Type" => "application/json" })

      stub_request(:get, "#{sandbox}/v1/transfers")
        .with(query: { "limit" => "2", "starting_after" => "txn_2" })
        .to_return(status: 200, body: {
          data: [{ id: "txn_3" }], has_more: false, page_size: 2
        }.to_json, headers: { "Content-Type" => "application/json" })

      ids = described_class.page_size(2).map(&:id)
      expect(ids).to eq(%w[txn_1 txn_2 txn_3])
    end
  end
end
