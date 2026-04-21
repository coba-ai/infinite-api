#!/usr/bin/env ruby
# frozen_string_literal: true

# Live sandbox verification. Hits write paths the read-only probes couldn't
# cover. Creates and cleans up test records where possible.
#
# Run: INFINITE_ACCESS_TOKEN=sk_sandbox_... bundle exec ruby script/verify_sandbox.rb

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "infinite"

Infinite.configure do |c|
  c.access_token = ENV.fetch("INFINITE_ACCESS_TOKEN")
  c.environment  = :sandbox
  c.retries      = 1
end

def section(title)
  puts
  puts "=" * 72
  puts "  #{title}"
  puts "=" * 72
end

def kv(label, value)
  v = value.is_a?(String) && value.length > 80 ? "#{value[0, 80]}..." : value.inspect
  puts "  #{label.to_s.ljust(28)} = #{v}"
end

stamp = Time.now.strftime("%Y%m%d%H%M%S")
results = { verified: [], discrepancies: [], errors: [] }

# ---------------------------------------------------------------------------
section "1. Customer.create_individual — minimal payload"
# ---------------------------------------------------------------------------

begin
  # Per OpenAPI CreateIndividualCustomerDto, the request body is flat — fields
  # like firstName/lastName/dateOfBirth live at the top level on create.
  # The response nests them under customerDetails.
  customer = Infinite::Customer.create_individual(
    customerName: "SDK Verifier #{stamp}",
    email: "sdk-test+#{stamp}@example.com",
    countryCode: "US",
    firstName: "SDK",
    lastName: "Verifier",
    dateOfBirth: "1990-01-01"
  )
  kv :class,     customer.class
  kv :persisted, customer.persisted?
  kv :id,        customer.id
  kv :type,      customer.type
  kv :status,    customer.status
  kv :email,     customer.email
  kv "customerDetails (partial)", customer.customerDetails&.slice("firstName", "lastName")
  puts "  (all attrs): #{customer.attributes.compact.keys.sort.join(", ")}"
  results[:verified] << "Customer create_individual"
  $customer_id = customer.id
rescue Infinite::ValidationError => e
  kv :status,        e.status
  kv :error_type,    e.error_type
  kv :message,       e.message
  kv :details,       e.details
  kv :errors_by_field, e.errors_by_field
  results[:discrepancies] << "Customer create rejected: #{e.message}"
rescue StandardError => e
  puts "  FAILED: #{e.class}: #{e.message}"
  results[:errors] << "Customer create: #{e.class}"
end

# ---------------------------------------------------------------------------
section "2. Customer.find + update (PATCH) + archive"
# ---------------------------------------------------------------------------

if $customer_id
  begin
    fetched = Infinite::Customer.find($customer_id)
    kv :found,     fetched.persisted?
    kv :same_id,   fetched.id == $customer_id
    kv :status,    fetched.status
    kv :customerDetails_keys, fetched.customerDetails&.keys&.sort

    # Update via a top-level field the UpdateCustomerDto schema accepts
    # (email / countryCode / customerDetails / addresses / preferences).
    # customerName is NOT in the update schema despite being in the response.
    fetched.update(email: "sdk-updated+#{stamp}@example.com")
    kv :email_after_update, fetched.email
    results[:verified] << "Customer find + update (PATCH email)"

    # Archive (DELETE)
    fetched.archive!
    kv :archived, !fetched.persisted?
    results[:verified] << "Customer archive (DELETE)"
  rescue StandardError => e
    puts "  FAILED: #{e.class}: #{e.message}"
    results[:errors] << "Customer find/update/archive: #{e.class} #{e.message.lines.first.strip}"
  end
end

# ---------------------------------------------------------------------------
section "3. 422 envelope lockdown — Customer with bad fields"
# ---------------------------------------------------------------------------

begin
  Infinite::Customer.create_individual!(email: "not-an-email", countryCode: "XX")
  puts "  unexpected: did not raise"
rescue Infinite::ValidationError => e
  kv :status,          e.status
  kv :error_type,      e.error_type
  kv :message,         e.message
  kv :details_size,    e.details.size
  kv :details_first,   e.details.first
  kv :errors_by_field, e.errors_by_field
  results[:verified] << "422 envelope"
rescue Infinite::BadRequest => e
  # API may return 400 instead of 422 for schema errors
  kv :status,          e.status
  kv :message,         e.message
  kv :details_size,    e.details.size
  results[:verified] << "Bad-fields error (#{e.status} #{e.class})"
rescue StandardError => e
  puts "  FAILED: #{e.class}: #{e.message}"
  results[:errors] << "422 lockdown: #{e.class}"
end

# ---------------------------------------------------------------------------
section "4. Webhook::Endpoint create + update (PUT) + destroy"
# ---------------------------------------------------------------------------

begin
  endpoint = Infinite::Webhook::Endpoint.create(
    url: "https://example.test/sdk-verify-#{stamp}",
    description: "SDK verification #{stamp}",
    filterTypes: ["transfer.created"]
  )
  kv :class,       endpoint.class
  kv :persisted,   endpoint.persisted?
  kv :id,          endpoint.id
  kv :url,         endpoint.url
  kv :secret_present, !endpoint.secret.to_s.empty?
  kv :disabled,    endpoint.disabled
  kv :filterTypes, endpoint.filterTypes
  puts "  (all attrs): #{endpoint.attributes.compact.keys.sort.join(", ")}"
  results[:verified] << "Webhook::Endpoint create"

  # UpdateEndpointDto accepts: url, description, filterTypes, metadata.
  # (Crucially NOT `disabled`, even though it's in the response.)
  # Use the SDK's .update() which sends only changed fields via dirty tracking.
  endpoint.update(description: "SDK verification #{stamp} (updated)")
  kv :description_after_update, endpoint.description
  results[:verified] << "Webhook::Endpoint update (PUT, dirty-only body)"

  endpoint.destroy
  kv :destroyed, !endpoint.persisted?
  results[:verified] << "Webhook::Endpoint destroy"
rescue StandardError => e
  puts "  FAILED: #{e.class}: #{e.message}"
  results[:errors] << "Webhook: #{e.class} #{e.message}"
end

# ---------------------------------------------------------------------------
section "5. Quote.create — immutable, verify response shape"
# ---------------------------------------------------------------------------

begin
  # Per CreateQuoteDto: sourceCurrency / destinationCurrency as top-level
  # strings, sourceAmount as an object with +rawValue+ (minor units string).
  # payinMethod / payoutMethod replace what we'd expect as "rail".
  quote = Infinite::Quote.create(
    sourceAmount: { rawValue: "10000", currency: "USD" },
    sourceCurrency: "USD",
    destinationCurrency: "USDC",
    payinMethod: "ACH",
    payoutMethod: "ETHEREUM",
    holdQuote: false
  )
  kv :class,        quote.class
  kv :persisted,    quote.persisted?
  kv :id,           quote.id
  kv :exchangeRate, quote.exchangeRate
  kv :sourceAmount, quote.sourceAmount
  kv :destinationAmount, quote.destinationAmount
  kv :expiresAt,    quote.expiresAt
  kv :lockable,     quote.lockable
  puts "  (all attrs): #{quote.attributes.compact.keys.sort.join(", ")}"
  results[:verified] << "Quote create"
rescue Infinite::APIError => e
  kv :status,          e.status
  kv :message,         e.message
  kv :errors_by_field, e.errors_by_field
  results[:discrepancies] << "Quote create: #{e.status} #{e.message}"
rescue StandardError => e
  puts "  FAILED: #{e.class}: #{e.message}"
  results[:errors] << "Quote: #{e.class}"
end

# ---------------------------------------------------------------------------
section "Summary"
# ---------------------------------------------------------------------------

puts
puts "  Verified (#{results[:verified].size}):"
results[:verified].each { |r| puts "    ✓ #{r}" }
puts "  Discrepancies (#{results[:discrepancies].size}):"
results[:discrepancies].each { |r| puts "    ⚠ #{r}" }
puts "  Errors (#{results[:errors].size}):"
results[:errors].each { |r| puts "    ✗ #{r}" }
puts
exit(results[:errors].empty? ? 0 : 1)
