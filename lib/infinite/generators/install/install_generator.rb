# frozen_string_literal: true

require "rails/generators"
require "rails/generators/base"

module Infinite
  module Generators
    # `rails g infinite:install` — drops config/initializers/infinite.rb and
    # prints next steps for setting the access token.
    class InstallGenerator < ::Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      desc "Creates config/initializers/infinite.rb with explicit configuration."

      def copy_initializer
        template "infinite.rb.tt", "config/initializers/infinite.rb"
      end

      def show_readme
        say "", :green
        say "infinite: initializer created at config/initializers/infinite.rb", :green
        say "", :green
        say "Next steps:"
        say "  1) Store your API key securely. Use Rails credentials:"
        say "       bin/rails credentials:edit"
        say "     ...and add:"
        say "       infinite:"
        say "         access_token: sk_sandbox_your_key_here"
        say ""
        say "     OR set INFINITE_ACCESS_TOKEN in your environment."
        say ""
        say "  2) Switch environments by changing config.environment to :production"
        say "     in config/initializers/infinite.rb."
        say ""
      end
    end
  end
end
