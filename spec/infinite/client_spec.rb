# frozen_string_literal: true

RSpec.describe Infinite::Client do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  describe "#get" do
    it "sends the Bearer auth header and JSON accept" do
      stub = stub_request(:get, "#{sandbox}/v1/customers/cus_1")
             .with(headers: {
                     "Authorization" => "Bearer sk_sandbox_test_token",
                     "Accept" => "application/json"
                   })
             .to_return(status: 200, body: '{"data":{"id":"cus_1"}}',
                        headers: { "Content-Type" => "application/json" })

      response = Infinite.client.get("/v1/customers/cus_1")
      expect(stub).to have_been_requested
      expect(response.data).to eq("id" => "cus_1")
    end

    it "serializes array query params as comma-joined strings" do
      stub_request(:get, "#{sandbox}/v1/customers")
        .with(query: { "expand" => "accounts,transfers", "status" => "ACTIVE" })
        .to_return(status: 200, body: '{"data":[]}', headers: { "Content-Type" => "application/json" })

      Infinite.client.get("/v1/customers", { expand: %w[accounts transfers], status: "ACTIVE" })
    end
  end

  describe "#post" do
    it "sets a generated Idempotency-Key on POST by default" do
      stub = stub_request(:post, "#{sandbox}/v1/customers/individuals")
             .with { |req| req.headers["Idempotency-Key"] && !req.headers["Idempotency-Key"].empty? }
             .to_return(status: 201, body: '{"data":{"id":"cus_new"}}',
                        headers: { "Content-Type" => "application/json" })

      Infinite.client.post("/v1/customers/individuals", { email: "ada@x" })
      expect(stub).to have_been_requested
    end

    it "honors an Idempotency-Key pushed via Infinite.with" do
      stub = stub_request(:post, "#{sandbox}/v1/customers/individuals")
             .with(headers: { "Idempotency-Key" => "my-fixed-key" })
             .to_return(status: 201, body: '{"data":{"id":"cus_new"}}',
                        headers: { "Content-Type" => "application/json" })

      Infinite.with(idempotency_key: "my-fixed-key") do
        Infinite.client.post("/v1/customers/individuals", { email: "ada@x" })
      end
      expect(stub).to have_been_requested
    end

    it "skips auto idempotency key when disabled" do
      Infinite.configure { |c| c.auto_idempotency_key = false }

      stub_request(:post, "#{sandbox}/v1/customers/individuals")
        .to_return(status: 201, body: '{"data":{}}', headers: { "Content-Type" => "application/json" })

      Infinite.client.post("/v1/customers/individuals", {})
      expect(a_request(:post, "#{sandbox}/v1/customers/individuals")
        .with { |r| r.headers["Idempotency-Key"].nil? }).to have_been_made
    end
  end

  describe "error mapping" do
    {
      400 => Infinite::BadRequest,
      401 => Infinite::Unauthorized,
      404 => Infinite::NotFound,
      409 => Infinite::Conflict,
      422 => Infinite::ValidationError,
      429 => Infinite::RateLimited,
      500 => Infinite::ServerError
    }.each do |status, klass|
      it "raises #{klass} on HTTP #{status}" do
        body = {
          error: "#{klass.name.split("::").last}Error",
          message: "failure", statusCode: status, requestId: "req_xyz"
        }.to_json
        stub_request(:get, "#{sandbox}/v1/fail").to_return(
          status: status, body: body,
          headers: { "Content-Type" => "application/json", "X-Request-Id" => "req_xyz" }
        )

        expect { Infinite.client.get("/v1/fail") }.to raise_error(klass) do |e|
          expect(e.status).to eq(status)
          expect(e.request_id).to eq("req_xyz")
        end
      end
    end

    it "exposes details on ValidationError" do
      stub_request(:post, "#{sandbox}/v1/customers").to_return(
        status: 422,
        body: {
          error: "ValidationError", message: "Invalid", statusCode: 422,
          details: [{ field: "email", message: "required" }]
        }.to_json,
        headers: { "Content-Type" => "application/json" }
      )

      expect { Infinite.client.post("/v1/customers", {}) }.to raise_error(Infinite::ValidationError) do |e|
        expect(e.errors_by_field).to eq("email" => "required")
      end
    end
  end
end
