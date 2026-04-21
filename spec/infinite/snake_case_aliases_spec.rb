# frozen_string_literal: true

RSpec.describe "snake_case attribute aliases" do
  let(:sandbox) { "https://sandbox.api.infinite.dev" }

  it "auto-defines snake_case readers/writers for camelCase attributes" do
    customer = Infinite::Customer.new(customerName: "Ada", countryCode: "US")

    expect(customer.customer_name).to eq("Ada")
    expect(customer.country_code).to eq("US")

    customer.customer_name = "Augusta"
    expect(customer.customerName).to eq("Augusta")
  end

  it "does not double-define when the name is already snake_case" do
    customer = Infinite::Customer.new(email: "ada@x.io", id: "cus_1")
    expect(customer.email).to eq("ada@x.io")
    expect(customer.id).to eq("cus_1")
  end

  it "shares dirty tracking between camelCase and snake_case accessors" do
    stub_request(:get, "#{sandbox}/v1/customers/cus_1").to_return(
      status: 200, body: '{"data":{"id":"cus_1","customerName":"Ada"}}',
      headers: { "Content-Type" => "application/json" }
    )
    customer = Infinite::Customer.find("cus_1")
    expect(customer.changed?).to be false

    customer.customer_name = "Augusta"
    expect(customer.changed?).to be true
    expect(customer.changes.keys).to include("customerName")
  end

  it "sends camelCase keys on the wire when saving via snake_case setter" do
    stub_request(:get, "#{sandbox}/v1/customers/cus_1").to_return(
      status: 200, body: '{"data":{"id":"cus_1","customerName":"Ada"}}',
      headers: { "Content-Type" => "application/json" }
    )
    customer = Infinite::Customer.find("cus_1")
    customer.customer_name = "Augusta"

    patch = stub_request(:patch, "#{sandbox}/v1/customers/cus_1")
            .with(body: { "customerName" => "Augusta" })
            .to_return(status: 200, body: '{"data":{"id":"cus_1","customerName":"Augusta"}}',
                       headers: { "Content-Type" => "application/json" })

    customer.save
    expect(patch).to have_been_requested
  end
end
