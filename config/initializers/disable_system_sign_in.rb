# frozen_string_literal: true

Rails.application.config.to_prepare do
  Decidim::System::Devise::SessionsController.prepend_before_action(only: [:new, :create]) do
    head :not_found if ENV["DISABLE_SYSTEM_SIGN_IN"] == "true"
  end
end
