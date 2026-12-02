# frozen_string_literal: true

# The site's static front door cannot display Devise's flash messages. Use the
# project landing for account flows, with configurable destinations after sign-in.

Rails.application.config.to_prepare do
  [Decidim::ApplicationController,
   *%w(Registrations Sessions Confirmations Passwords Invitations Unlocks OmniauthRegistrations TwoFactorChallenges PasskeySessions)
     .map { |name| "Decidim::Devise::#{name}Controller".constantize }].each do |controller|
    controller.prepend(Dbc::AccountLanding)
  end

  Decidim::Surveys::SurveysController.helper_method(:dbc_skip_survey_path)
end
