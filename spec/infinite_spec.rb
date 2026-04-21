# frozen_string_literal: true

RSpec.describe Infinite do
  describe "VERSION" do
    it "is a non-empty string" do
      expect(Infinite::VERSION).to be_a(String).and(satisfy { |v| !v.empty? })
    end
  end

  describe ".configure" do
    it "yields the global configuration and persists settings" do
      Infinite.configure do |c|
        c.access_token = "sk_live_xyz"
        c.environment  = :production
      end
      expect(Infinite.config.access_token).to eq("sk_live_xyz")
      expect(Infinite.config.environment).to eq(:production)
    end
  end

  describe ".with" do
    it "overrides config inside the block only" do
      Infinite.configure { |c| c.access_token = "original" }

      observed = nil
      Infinite.with(access_token: "override") do
        observed = Infinite.effective_config.access_token
      end

      expect(observed).to eq("override")
      expect(Infinite.effective_config.access_token).to eq("original")
    end

    it "restores overrides even when the block raises" do
      Infinite.configure { |c| c.access_token = "original" }

      expect do
        Infinite.with(access_token: "override") { raise "boom" }
      end.to raise_error("boom")

      expect(Infinite.effective_config.access_token).to eq("original")
    end
  end

  describe ".healthy?" do
    it "returns true on 200 from /health" do
      stub_request(:get, "https://sandbox.api.infinite.dev/health")
        .to_return(status: 200, body: '{"status":"ok"}', headers: { "Content-Type" => "application/json" })

      expect(Infinite.healthy?).to be true
    end

    it "returns false when health check fails" do
      stub_request(:get, "https://sandbox.api.infinite.dev/health").to_return(status: 503, body: "{}")
      expect(Infinite.healthy?).to be false
    end
  end
end
