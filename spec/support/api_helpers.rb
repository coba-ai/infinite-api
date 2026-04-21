# frozen_string_literal: true

module APIHelpers
  SANDBOX = "https://sandbox.api.infinite.dev"

  def stub_infinite(method, path, status: 200, body: {}, request_body: nil, query: nil)
    url = "#{SANDBOX}#{path}"
    req = stub_request(method, url)
    req = req.with(query: query) if query
    req = req.with(body: request_body) if request_body
    req.to_return(
      status: status,
      headers: { "Content-Type" => "application/json", "X-Request-Id" => "req_test_#{SecureRandom.hex(4)}" },
      body: body.to_json
    )
  end
end

RSpec.configure do |c|
  c.include APIHelpers
end
