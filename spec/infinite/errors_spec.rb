# frozen_string_literal: true

RSpec.describe Infinite::APIError do
  describe "#errors_by_field" do
    it "returns a {field => message} hash" do
      err = Infinite::ValidationError.new(
        "Invalid",
        status: 422,
        details: [
          { "field" => "email", "message" => "Invalid email" },
          { "field" => "amount", "message" => "Must be > 0" }
        ]
      )
      expect(err.errors_by_field).to eq("email" => "Invalid email", "amount" => "Must be > 0")
    end

    it "returns an empty hash when details are absent" do
      err = Infinite::BadRequest.new("Bad", status: 400)
      expect(err.errors_by_field).to eq({})
    end
  end

  describe "default message" do
    it "includes status, type, and request_id when available" do
      err = Infinite::NotFound.new(
        nil, status: 404, error_type: "NotFoundError", request_id: "req_abc"
      )
      expect(err.message).to eq("NotFoundError (404) — request_id=req_abc")
    end
  end
end

RSpec.describe Infinite::STATUS_ERRORS do
  it "maps every documented status to a typed error class" do
    expect(described_class).to include(
      400 => Infinite::BadRequest,
      401 => Infinite::Unauthorized,
      403 => Infinite::Forbidden,
      404 => Infinite::NotFound,
      409 => Infinite::Conflict,
      422 => Infinite::ValidationError,
      429 => Infinite::RateLimited,
      500 => Infinite::ServerError,
      502 => Infinite::BadGateway,
      503 => Infinite::ServiceUnavailable,
      504 => Infinite::GatewayTimeout
    )
  end
end
