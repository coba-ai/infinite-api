# frozen_string_literal: true

module Infinite
  class TestWidget < Base
    collection_path "/v1/widgets"
    attribute :id,    :string
    attribute :name,  :string
    attribute :price, :integer
    action :activate
  end
end

RSpec.describe Infinite::Base do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe ".find" do
    it "GETs the member path and returns a hydrated, persisted record" do
      stub_request(:get, "#{sandbox}/v1/widgets/w_1")
        .to_return(status: 200, body: '{"data":{"id":"w_1","name":"Foo","price":100}}',
                   headers: { "Content-Type" => "application/json" })

      widget = Infinite::TestWidget.find("w_1")
      expect(widget).to be_persisted
      expect(widget.name).to eq("Foo")
      expect(widget.price).to eq(100)
      expect(widget.changed?).to be false
    end

    it "raises NotFound on 404" do
      stub_request(:get, "#{sandbox}/v1/widgets/missing")
        .to_return(status: 404, body: '{"error":"NotFoundError","statusCode":404,"message":"not found"}',
                   headers: { "Content-Type" => "application/json" })

      expect { Infinite::TestWidget.find("missing") }.to raise_error(Infinite::NotFound)
    end
  end

  describe ".create" do
    it "POSTs the attributes and returns a persisted record" do
      stub_request(:post, "#{sandbox}/v1/widgets")
        .with(body: hash_including("name" => "Bar", "price" => 99))
        .to_return(status: 201, body: '{"data":{"id":"w_new","name":"Bar","price":99}}',
                   headers: { "Content-Type" => "application/json" })

      widget = Infinite::TestWidget.create(name: "Bar", price: 99)
      expect(widget).to be_persisted
      expect(widget.id).to eq("w_new")
    end

    it "returns an unpersisted record with populated errors on 422" do
      stub_request(:post, "#{sandbox}/v1/widgets").to_return(
        status: 422,
        body: {
          error: "ValidationError", message: "Invalid", statusCode: 422,
          details: [{ field: "name", message: "is required" }]
        }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

      widget = Infinite::TestWidget.create(price: 10)
      expect(widget).not_to be_persisted
      expect(widget.errors[:name]).to include("is required")
    end
  end

  describe "#save on update" do
    it "PATCHes only changed attributes" do
      stub_request(:get, "#{sandbox}/v1/widgets/w_1").to_return(
        status: 200, body: '{"data":{"id":"w_1","name":"Foo","price":100}}',
        headers: { "Content-Type" => "application/json" }
      )
      widget = Infinite::TestWidget.find("w_1")
      widget.price = 200

      patch = stub_request(:patch, "#{sandbox}/v1/widgets/w_1")
              .with(body: { "price" => 200 })
              .to_return(status: 200, body: '{"data":{"id":"w_1","name":"Foo","price":200}}',
                         headers: { "Content-Type" => "application/json" })

      expect(widget.save).to be true
      expect(patch).to have_been_requested
    end
  end

  describe "#destroy" do
    it "DELETEs the member path and marks the record no longer persisted" do
      stub_request(:get, "#{sandbox}/v1/widgets/w_1").to_return(
        status: 200, body: '{"data":{"id":"w_1"}}',
        headers: { "Content-Type" => "application/json" }
      )
      widget = Infinite::TestWidget.find("w_1")

      stub_request(:delete, "#{sandbox}/v1/widgets/w_1")
        .to_return(status: 204, body: "", headers: { "Content-Type" => "application/json" })

      widget.destroy
      expect(widget).not_to be_persisted
    end
  end

  describe "actions" do
    it "defines a bang method that POSTs to the action sub-path" do
      stub_request(:get, "#{sandbox}/v1/widgets/w_1").to_return(
        status: 200, body: '{"data":{"id":"w_1","name":"Foo"}}',
        headers: { "Content-Type" => "application/json" }
      )
      widget = Infinite::TestWidget.find("w_1")

      activate = stub_request(:post, "#{sandbox}/v1/widgets/w_1/activate")
                 .to_return(status: 200, body: '{"data":{"id":"w_1","name":"Foo","price":0}}',
                            headers: { "Content-Type" => "application/json" })

      widget.activate!
      expect(activate).to have_been_requested
    end
  end
end
