# frozen_string_literal: true

# Smoke-test the Rails integration without pulling in a full Rails runtime.
# For end-to-end Railtie testing, the gem should be installed in a Rails app
# and exercised there.

RSpec.describe "Rails integration" do
  it "exposes the install generator file and template" do
    gen_path = File.expand_path(
      "../../lib/infinite/generators/install/install_generator.rb", __dir__
    )
    expect(File).to exist(gen_path)

    template_path = File.expand_path(
      "../../lib/infinite/generators/install/templates/infinite.rb.tt", __dir__
    )
    expect(File).to exist(template_path)
    template = File.read(template_path)
    expect(template).to include("Infinite.configure")
    expect(template).to include("Rails.application.credentials")
  end

  it "defines an Infinite::Railtie class when Rails::Railtie is present" do
    stub_const("Rails::Railtie", Class.new do
      def self.initializer(_name, &); end
      def self.generators(&); end
    end)

    load File.expand_path("../../lib/infinite/railtie.rb", __dir__)
    expect(Infinite::Railtie).to be_a(Class)
    expect(Infinite::Railtie.ancestors).to include(Rails::Railtie)
  end
end
