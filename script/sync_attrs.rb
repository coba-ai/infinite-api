#!/usr/bin/env ruby
# frozen_string_literal: true

# Parse docs/openapi_production.json and emit the attribute DSL per SDK
# resource. Copy the output into each lib/infinite/resources/<name>.rb to
# replace the hand-picked attribute lists.
#
# Usage: bundle exec ruby script/sync_attrs.rb [resource_name...]

require "json"
require "set"

ROOT = File.expand_path("..", __dir__)
SPEC = JSON.parse(File.read("#{ROOT}/docs/openapi_production.json"))

# Resource name (in SDK) → primary GET-by-id path used to find the schema.
# For resources without a get-by-id, use the list endpoint and unwrap the
# array item schema.
RESOURCES = {
  "Account" => { path: "/v1/accounts/{id}", kind: :single },
  "Counterparty" => { path: "/v1/counterparties/{id}", kind: :single },
  "Customer" => { path: "/v1/customers/{id}",                kind: :single },
  "Document" => { path: "/v1/documents/{id}",                kind: :single },
  "ExternalBankAccount" => { path: "/v1/external-bank-accounts", kind: :create_body },
  "ExternalWallet" => { path: "/v1/external-wallets", kind: :create_body },
  "FixedRoute" => { path: "/v1/fixed-routes/{id}", kind: :single },
  "Organization" => { path: "/v1/organizations/current", kind: :single },
  "Quote" => { path: "/v1/quotes/{id}", kind: :single },
  "TermsOfService" => { path: "/v1/tos/{id}", kind: :single },
  "Transfer" => { path: "/v1/transfers/{id}", kind: :single },
  "Webhook::Endpoint" => { path: "/v1/webhooks/endpoints", kind: :list_item }
}.freeze

TYPE_MAP = {
  "string" => :string,
  "integer" => :integer,
  "number" => :float,
  "boolean" => :boolean
}.freeze

FORMAT_MAP = {
  "date-time" => :datetime,
  "date" => :date
}.freeze

def deref(spec, ref)
  return nil unless ref

  parts = ref.delete_prefix("#/").split("/")
  parts.reduce(spec) { |acc, key| acc[key] }
end

def resolve_schema(spec, schema)
  return nil if schema.nil?
  return resolve_schema(spec, deref(spec, schema["$ref"])) if schema["$ref"]

  if schema["allOf"]
    merged = { "type" => "object", "properties" => {}, "required" => [] }
    schema["allOf"].each do |part|
      sub = resolve_schema(spec, part)
      next unless sub

      (sub["properties"] || {}).each { |k, v| merged["properties"][k] ||= v }
      merged["required"] = (merged["required"] + (sub["required"] || [])).uniq
    end
    return merged
  end

  schema
end

def schema_for(spec, resource)
  cfg = RESOURCES[resource]
  path = spec.dig("paths", cfg[:path]) or abort("no path for #{resource}: #{cfg[:path]}")

  case cfg[:kind]
  when :single
    op = path["get"] or abort("no GET on #{cfg[:path]}")
    resp = op.dig("responses", "200") || op.dig("responses", "default")
    schema = resp.dig("content", "application/json", "schema")
    unwrap_data(resolve_schema(spec, schema))
  when :list_item
    op = path["get"]
    resp = op.dig("responses", "200")
    schema = resolve_schema(spec, resp.dig("content", "application/json", "schema"))
    items = schema.dig("properties", "data", "items") ||
            (schema["type"] == "array" ? schema["items"] : nil)
    resolve_schema(spec, items)
  when :create_body
    op = path["post"]
    req_schema = op.dig("requestBody", "content", "application/json", "schema")
    resolve_schema(spec, req_schema)
  end
end

# Unwrap {data: { ... }} envelopes so we get the resource fields directly.
def unwrap_data(schema)
  return schema unless schema.is_a?(Hash)

  props = schema["properties"] || {}
  if props.key?("data") && props.size <= 3
    inner = props["data"]
    inner = { "properties" => inner["properties"] } if inner.is_a?(Hash) && inner["properties"]
    return resolve_schema(SPEC, inner) if inner.is_a?(Hash)
  end
  schema
end

def attr_type(prop)
  fmt = prop["format"]
  return FORMAT_MAP[fmt] if fmt && FORMAT_MAP[fmt]

  t = prop["type"]
  return :string if t == "string"

  TYPE_MAP[t] || nil # nil => typeless (passes through)
end

def emit(resource)
  schema = schema_for(SPEC, resource)
  unless schema.is_a?(Hash) && schema["properties"]
    warn "  #{resource}: no properties found — skipping"
    return
  end

  props = schema["properties"]
  name_width = props.keys.map(&:length).max || 10

  puts "# ===== #{resource} ===== (#{props.size} fields)"
  props.each do |name, prop|
    prop = resolve_schema(SPEC, prop)
    type = attr_type(prop)
    desc = (prop["description"] || "").to_s.lines.first&.strip
    line = if type
             "attribute :#{name.ljust(name_width)}, :#{type}"
           else
             "attribute :#{name.ljust(name_width)}"
           end
    line += "   # #{desc}" if desc && !desc.empty?
    puts line
  end
  puts
end

targets = ARGV.empty? ? RESOURCES.keys : ARGV
targets.each { |r| emit(r) }
