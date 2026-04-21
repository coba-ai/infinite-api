# frozen_string_literal: true

module Infinite
  class TestItem < Base
    collection_path "/v1/items"
    attribute :id, :string
    attribute :status, :string
  end

  class TestTransfer < Base
    collection_path "/v1/transfers"
    attribute :id, :string
  end
end

RSpec.describe Infinite::Query do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe "chaining" do
    it "serializes .where, .order, and .limit into query params" do
      stub_request(:get, "#{sandbox}/v1/items")
        .with(query: { "status" => "ACTIVE", "sort" => "-createdAt", "limit" => "5" })
        .to_return(status: 200, body: '{"data":[],"total":0,"limit":5,"offset":0}',
                   headers: { "Content-Type" => "application/json" })

      Infinite::TestItem.where(status: "ACTIVE").order("-createdAt").limit(5).to_a
    end
  end

  describe "offset pagination" do
    it "walks all pages transparently via .each" do
      stub_request(:get, "#{sandbox}/v1/items")
        .with(query: { "limit" => "2" })
        .to_return(status: 200, body: {
          data: [{ id: "i_1" }, { id: "i_2" }], total: 3, limit: 2, offset: 0
        }.to_json, headers: { "Content-Type" => "application/json" })

      stub_request(:get, "#{sandbox}/v1/items")
        .with(query: { "limit" => "2", "offset" => "2" })
        .to_return(status: 200, body: {
          data: [{ id: "i_3" }], total: 3, limit: 2, offset: 2
        }.to_json, headers: { "Content-Type" => "application/json" })

      ids = Infinite::TestItem.limit(2).map(&:id)
      expect(ids).to eq(%w[i_1 i_2 i_3])
    end
  end

  describe "cursor pagination" do
    it "follows page_next until has_more is false" do
      # page_next URL echoes page_size (API quirk) but we ignore that and
      # carry our original limit forward.
      page_next_url = "https://sandbox.api.infinite.dev/v1/transfers?page_size=2&starting_after=t_2"

      stub_request(:get, "#{sandbox}/v1/transfers")
        .with(query: { "limit" => "2" })
        .to_return(status: 200, body: {
          data: [{ id: "t_1" }, { id: "t_2" }], has_more: true,
          page_size: 2, page_next: page_next_url, page_prev: nil
        }.to_json, headers: { "Content-Type" => "application/json" })

      stub_request(:get, "#{sandbox}/v1/transfers")
        .with(query: { "limit" => "2", "starting_after" => "t_2" })
        .to_return(status: 200, body: {
          data: [{ id: "t_3" }], has_more: false, page_size: 2, page_next: nil
        }.to_json, headers: { "Content-Type" => "application/json" })

      ids = Infinite::TestTransfer.page_size(2).map(&:id)
      expect(ids).to eq(%w[t_1 t_2 t_3])
    end
  end
end
