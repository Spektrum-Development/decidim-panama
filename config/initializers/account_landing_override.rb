# frozen_string_literal: true

# Configure where Devise sends users after account steps, including the optional
# survey after sign-in.

Rails.application.config.to_prepare do
  [Decidim::ApplicationController,
   *%w(Registrations Sessions Confirmations Passwords Invitations Unlocks OmniauthRegistrations TwoFactorChallenges PasskeySessions)
     .map { |name| "Decidim::Devise::#{name}Controller".constantize }].each do |controller|
    controller.prepend(Dbc::AccountLanding)
  end

  Decidim::ApplicationController.after_action(:dbc_clear_public_return_path)
  Decidim::Surveys::SurveysController.helper_method(:dbc_skip_survey_path)
end
