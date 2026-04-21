# frozen_string_literal: true

# Sanity guard: the test suite must never hit production. Three layers
# enforce this; this spec proves each one is live.

RSpec.describe "test isolation from production" do
  describe "layer 1 — spec_helper default config" do
    it "always configures :sandbox before every example" do
      expect(Infinite.config.environment).to eq(:sandbox)
      expect(Infinite.effective_config.effective_base_url)
        .to eq("https://sandbox.api.infinite.dev")
    end

    it "uses a sandbox-prefixed test token (never an sk_live_...)" do
      expect(Infinite.config.access_token).to start_with("sk_sandbox_")
    end
  end

  # Either error class is acceptable — both mean "no real HTTP went out."
  # WebMock raises its own when net connect is disabled; VCR (which wraps
  # WebMock per spec/support/vcr.rb) raises UnhandledHTTPRequestError when
  # there's no cassette. The point is that *nothing* reaches the network.
  blocking_errors = [WebMock::NetConnectNotAllowedError, VCR::Errors::UnhandledHTTPRequestError]

  describe "layer 2 — no stub, no cassette → request is blocked" do
    it "blocks a request even if environment is misconfigured to :production" do
      Infinite.configure { |c| c.environment = :production }
      expect(Infinite.effective_config.effective_base_url).to eq("https://api.infinite.dev")

      expect { Infinite.client.get("/v1/customers") }
        .to raise_error(an_instance_of(blocking_errors.first).or(an_instance_of(blocking_errors.last)))
    end

    it "blocks requests to any unstubbed host when base_url is explicitly overridden" do
      Infinite.configure { |c| c.base_url = "https://some.other.test" }

      expect { Infinite.client.get("/v1/anything") }
        .to raise_error(an_instance_of(blocking_errors.first).or(an_instance_of(blocking_errors.last)))
    end
  end
end
