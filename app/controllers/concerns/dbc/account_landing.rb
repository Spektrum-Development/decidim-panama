# frozen_string_literal: true

module Dbc
  module AccountLanding
    protected

    # Registered, address not confirmed yet: Devise's default is the root
    def after_inactive_sign_up_path_for(_resource)
      dbc_account_landing || super
    end

    # Apply the optional landing only when Devise reaches its sign-in fallback.
    def after_sign_in_path_for(resource)
      @dbc_signing_in = request.format.html? && resource.is_a?(Decidim::User)
      super
    ensure
      @dbc_signing_in = false
    end

    # Signed in or confirmed with no page stored to return to: Devise's default is the root
    def signed_in_root_path(resource_or_scope)
      if @dbc_signing_in
        survey_path = dbc_optional_survey_path(resource_or_scope)
        return survey_path if survey_path

        return dbc_after_login_path if dbc_after_login_path
      end

      dbc_account_landing || super
    end

    private

    def dbc_optional_survey_path(user)
      return unless user.tos_accepted?

      survey = dbc_onboarding_survey(user.organization)
      return unless survey&.visible? && survey.open? && survey.questionnaire
      return if survey.questionnaire.responded_by?(user)
      return unless Decidim::ActionAuthorizer.new(user, :respond, survey.component, survey).authorize.ok?

      Decidim::EngineRouter.main_proxy(survey.component).survey_path(survey)
    end

    def dbc_onboarding_survey(organization)
      survey_id = ENV["ONBOARDING_SURVEY_ID"].presence
      return unless survey_id

      surveys = Decidim::Surveys::Survey.where(component: Decidim::Component.for_organization(organization:)) # rubocop:disable Decidim/OrganizationScopedFinder -- components are scoped to this organization
      surveys.find_by(id: survey_id)
    end

    def dbc_after_login_path
      path = ENV["AFTER_LOGIN_PATH"].to_s
      path if path.match?(%r{\A/(?!/)[^\\[:space:][:cntrl:]]*\z})
    end

    def dbc_skip_survey_path
      return unless current_user && ENV["ONBOARDING_SURVEY_ID"].presence == questionnaire_for.id.to_s

      dbc_after_login_path || dbc_account_landing || decidim.root_path
    end

    # In the language the step was taken in, which the message is written in
    def dbc_account_landing
      slug = ENV.fetch("PROJECT_SLUG", "")
      return "/#{I18n.locale}/processes/#{slug}" if slug.present?

      "/#{I18n.locale}/processes" if current_organization && Decidim::ParticipatoryProcess.exists?(organization: current_organization)
    end
  end
end
