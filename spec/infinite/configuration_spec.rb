# frozen_string_literal: true

RSpec.describe Infinite::Configuration do
  subject(:config) { described_class.new }

  describe "#effective_base_url" do
    it "defaults to production when environment is :production" do
      config.environment = :production
      expect(config.effective_base_url).to eq("https://api.infinite.dev")
    end

    it "uses sandbox URL when environment is :sandbox" do
      config.environment = :sandbox
      expect(config.effective_base_url).to eq("https://sandbox.api.infinite.dev")
    end

    it "honors an explicit base_url override" do
      config.base_url = "https://custom.example.com"
      expect(config.effective_base_url).to eq("https://custom.example.com")
    end
  end

  describe "#validate!" do
    it "raises when access_token is blank" do
      config.access_token = nil
      expect { config.validate! }.to raise_error(Infinite::ConfigurationError, /access_token/)
    end

    it "raises on invalid environment" do
      config.access_token = "sk_live_x"
      config.environment  = :staging
      expect { config.validate! }.to raise_error(Infinite::ConfigurationError, /environment/)
    end

    it "returns true when valid" do
      config.access_token = "sk_sandbox_x"
      config.environment  = :sandbox
      expect(config.validate!).to be true
    end
  end

  describe "#merge" do
    it "returns a new config with overrides applied" do
      config.access_token = "original"
      merged = config.merge(access_token: "new", dev_org_id: "org_1")
      expect(merged.access_token).to eq("new")
      expect(merged.dev_org_id).to eq("org_1")
      expect(config.access_token).to eq("original") # unmutated
    end

    it "ignores unknown keys" do
      merged = config.merge(access_token: "new", totally_fake: 42)
      expect(merged.access_token).to eq("new")
    end
  end
end
