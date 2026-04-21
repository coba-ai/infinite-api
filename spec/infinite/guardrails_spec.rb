# frozen_string_literal: true

RSpec.describe "SDK guardrails" do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe "singleton resources" do
    it "raise NotSupported on .find" do
      expect { Infinite::Organization.find("anything") }
        .to raise_error(Infinite::NotSupported, /singleton/)
    end

    it "raise NotSupported on .all / .where" do
      expect { Infinite::Organization.all }
        .to raise_error(Infinite::NotSupported, /singleton/)
    end
  end

  describe "cursor-paginated .count" do
    it "raises NotSupported on Transfer.count (cursor pagination)" do
      stub_request(:get, "#{sandbox}/v1/transfers")
        .with(query: { "limit" => "1" })
        .to_return(
          status: 200,
          body: { data: [{ id: "txn_1" }], has_more: true, page_size: 1 }.to_json,
          headers: { "Content-Type" => "application/json" }
        )

      expect { Infinite::Transfer.count }
        .to raise_error(Infinite::NotSupported, /cursor pagination/)
    end
  end

  describe "idempotency scoping" do
    before do
      stub_const("Infinite::Widget", Class.new(Infinite::Base) do
        collection_path "/v1/widgets"
        attribute :id, :string
        action :submit
      end)
    end

    it "attaches Idempotency-Key on resource create" do
      stub = stub_request(:post, "#{sandbox}/v1/widgets")
             .with { |req| req.headers["Idempotency-Key"].to_s.length > 20 }
             .to_return(status: 201, body: '{"data":{"id":"w_1"}}',
                        headers: { "Content-Type" => "application/json" })

      Infinite::Widget.create
      expect(stub).to have_been_requested
    end

    it "does NOT attach Idempotency-Key on action POST" do
      stub_request(:get, "#{sandbox}/v1/widgets/w_1")
        .to_return(status: 200, body: '{"data":{"id":"w_1"}}',
                   headers: { "Content-Type" => "application/json" })

      widget = Infinite::Widget.find("w_1")

      action = stub_request(:post, "#{sandbox}/v1/widgets/w_1/submit")
               .with { |req| req.headers["Idempotency-Key"].nil? }
               .to_return(status: 200, body: '{"data":{"id":"w_1"}}',
                          headers: { "Content-Type" => "application/json" })

      widget.submit!
      expect(action).to have_been_requested
    end
  end
end
