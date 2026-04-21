# frozen_string_literal: true

require_relative "lib/infinite/version"

Gem::Specification.new do |spec|
  spec.name          = "infinite-api"
  spec.version       = Infinite::VERSION
  spec.authors       = ["Abraham Kuri"]
  spec.email         = ["abkuri88@gmail.com"]

  spec.summary       = "Ruby SDK for the Infinite API with an ActiveRecord-like DSL."
  spec.description   = "Idiomatic Ruby client for the Infinite API (https://infinite.dev). " \
                       "Provides an ActiveRecord-style interface (find, where, create, update, destroy), " \
                       "typed attributes via ActiveModel, automatic pagination, a typed error hierarchy, " \
                       "and Rails integration via a Railtie and install generator."
  spec.homepage      = "https://github.com/coba-ai/infinite-api"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 3.1.0"

  spec.metadata["homepage_uri"]      = spec.homepage
  spec.metadata["source_code_uri"]   = spec.homepage
  spec.metadata["changelog_uri"]     = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"]   = "#{spec.homepage}/issues"
  spec.metadata["documentation_uri"] = "https://docs.infinite.dev"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir[
    "lib/**/*.rb",
    "lib/**/*.tt",
    "README.md",
    "CHANGELOG.md",
    "LICENSE.txt",
    "infinite-api.gemspec"
  ]
  spec.require_paths = ["lib"]

  spec.add_dependency "activemodel",   ">= 6.1", "< 9.0"
  spec.add_dependency "activesupport", ">= 6.1", "< 9.0"
  spec.add_dependency "faraday",       "~> 2.9"
  spec.add_dependency "faraday-retry", "~> 2.2"
  spec.add_dependency "zeitwerk",      "~> 2.6"

  spec.add_development_dependency "pry",           "~> 0.14"
  spec.add_development_dependency "rake",          "~> 13.0"
  spec.add_development_dependency "rspec",         "~> 3.13"
  spec.add_development_dependency "rubocop",       "~> 1.60"
  spec.add_development_dependency "rubocop-rspec", "~> 2.26"
  spec.add_development_dependency "vcr",           "~> 6.3"
  spec.add_development_dependency "webmock",       "~> 3.23"
  spec.add_development_dependency "yard",          "~> 0.9"
end
