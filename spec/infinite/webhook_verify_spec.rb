# frozen_string_literal: true

RSpec.describe Infinite::Webhook do
  describe ".verify!" do
    let(:secret)  { "whsec_test_123" }
    let(:payload) { '{"type":"transfer.completed","data":{"id":"txn_1"}}' }
    let(:valid_signature) { OpenSSL::HMAC.hexdigest("SHA256", secret, payload) }

    it "returns true when the signature matches" do
      expect(
        described_class.verify!(payload: payload, signature: valid_signature, secret: secret)
      ).to be true
    end

    it "tolerates a 'sha256=' prefix on the signature header" do
      expect(
        described_class.verify!(
          payload: payload, signature: "sha256=#{valid_signature}", secret: secret
        )
      ).to be true
    end

    it "raises InvalidSignature on mismatch" do
      expect do
        described_class.verify!(payload: payload, signature: "deadbeef", secret: secret)
      end.to raise_error(Infinite::Webhook::InvalidSignature, /mismatch/)
    end

    it "raises when signature is missing" do
      expect do
        described_class.verify!(payload: payload, signature: "", secret: secret)
      end.to raise_error(Infinite::Webhook::InvalidSignature, /signature header/)
    end

    it "raises when secret is missing" do
      expect do
        described_class.verify!(payload: payload, signature: valid_signature, secret: nil)
      end.to raise_error(Infinite::Webhook::InvalidSignature, /secret/)
    end

    it "rejects a signature of the correct length but wrong value" do
      tampered_sig = "f" * valid_signature.length
      expect do
        described_class.verify!(payload: payload, signature: tampered_sig, secret: secret)
      end.to raise_error(Infinite::Webhook::InvalidSignature)
    end
  end
end
