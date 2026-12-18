# frozen_string_literal: true

# This file is copied to spec/ when you run 'rails generate rspec:install'

require "spec_helper"
require "simplecov"
SimpleCov.start "rails"
ENV["RAILS_ENV"] ||= "test"

# The Panama Conecta provider is conditionally mounted during application boot.
# These public dummy values make its routes available to mocked system specs in
# CI; OmniAuth test mode prevents any request from reaching the external API.
ENV.delete("CONECTA_CLIENT_DOMAIN")
# Exercise optional modes explicitly in specs, independently of local deployment settings.
ENV["CONECTA_LOGIN_ONLY"] = "false"
ENV["CONECTA_LOGIN_ENABLED"] = "false"
ENV["CONECTA_VERIFICATION_ENABLED"] = "true"
ENV["CONECTA_RETAIN_IDENTITY_ON_DELETE"] = "true"
ENV["CONECTA_USE_EMAIL"] = "false"
ENV["CONECTA_CLIENT_ID"] ||= "panama-conecta-test-client"
ENV["CONECTA_CLIENT_TOKEN"] ||= "panama-conecta-test-token"
ENV["CONECTA_SITE"] ||= "conecta.example.org"
ENV["CONECTA_API_SITE"] ||= "conecta-api.example.org"

require File.expand_path("../config/environment", __dir__)
# Prevent database truncation if the environment is production
abort("The Rails environment is running in production mode!") if Rails.env.production?
require "rspec/rails"
# Add additional requires below this line. Rails is not loaded until this point!

require "decidim/dev"

Decidim::Dev.dummy_app_path = File.expand_path(File.join(__dir__, ".."))

require "decidim/dev/test/base_spec_helper"

# Chrome 158 rejects Capybara's Storage.clearDataForOrigin call with origin "*".
# Use the base Selenium reset, which clears cookies and storage for the current origin.
Capybara::Selenium::Driver::ChromeDriver.class_eval do
  def reset!
    return unless @browser

    switch_to_window(window_handles.first)
    window_handles.slice(1..).each { |win| close_window(win) }
    super
  end
end

# Requires supporting ruby files with custom matchers and macros, etc, in
# spec/support/ and its subdirectories. Files matching `spec/**/*_spec.rb` are
# run as spec files by default. This means that files in spec/support that end
# in _spec.rb will both be required and run as specs, causing the specs to be
# run twice. It is recommended that you do not name files matching this glob to
# end with _spec.rb. You can configure this pattern with the --pattern
# option on the command line or in ~/.rspec, .rspec or `.rspec-local`.
#
# The following line is provided for convenience purposes. It has the downside
# of increasing the boot-up time by auto-requiring all files in the support
# directory. Alternatively, in the individual `*_spec.rb` files, manually
# require only the support files necessary.
#
# Dir[Rails.root.join('spec', 'support', '**', '*.rb')].sort.each { |f| require f }

# Checks for pending migrations and applies them before tests are run.
# If you are not using ActiveRecord, you can remove these lines.
begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end
RSpec.configure do |config|
  # Remove this line if you're not using ActiveRecord or ActiveRecord fixtures
  config.fixture_paths = [Rails.root.join("spec/fixtures").to_s]

  # If you're not using ActiveRecord, or you'd prefer not to run each of your
  # examples within a transaction, remove the following line or assign false
  # instead of true.
  # config.use_transactional_fixtures = true

  # You can uncomment this line to turn off ActiveRecord support entirely.
  # config.use_active_record = false

  # RSpec Rails can automatically mix in different behaviours to your tests
  # based on their file location, for example enabling you to call `get` and
  # `post` in specs under `spec/controllers`.
  #
  # You can disable this behaviour by removing the line below, and instead
  # explicitly tag your specs with their type, e.g.:
  #
  #     RSpec.describe UsersController, type: :controller do
  #       # ...
  #     end
  #
  # The different available types are documented in the features, such as in
  # https://relishapp.com/rspec/rspec-rails/docs
  config.infer_spec_type_from_file_location!

  # Filter lines from Rails gems in backtraces.
  config.filter_rails_from_backtrace!
  # arbitrary gems may also be filtered via:
  # config.filter_gems_from_backtrace("gem name")
end
