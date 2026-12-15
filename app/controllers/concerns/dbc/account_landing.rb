# frozen_string_literal: true

module Dbc
  module AccountLanding
    protected

    # Registered, address not confirmed yet: Devise's default is the root
    def after_inactive_sign_up_path_for(_resource)
      dbc_after_login_path || super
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
      survey_path = dbc_optional_survey_path(resource_or_scope) if @dbc_signing_in

      survey_path || dbc_after_login_path || super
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
      return unless path.match?(%r{\A/(?!/)[^\\[:space:][:cntrl:]]*\z})

      first_segment = path.delete_prefix("/").split(%r{[/?#]}, 2).first
      return path if Decidim.available_locales.map(&:to_s).include?(first_segment)

      "/#{I18n.locale}#{path}"
    end

    # Decidim stores public pages too, including the page reloaded after sign-out.
    # Keep return destinations from requests that sent the guest to sign-in.
    def dbc_clear_public_return_path
      return if current_user || !response.successful? || skip_store_location? || redirect_url.present?
      return store_location_for(:user, request.fullpath) if dbc_conecta_return_page?
      return unless dbc_custom_landing?

      destination = stored_location_for(:user)
      store_location_for(:user, destination) if destination.present? && destination != request.fullpath
    end

    def dbc_custom_landing?
      ENV["ONBOARDING_SURVEY_ID"].present? || dbc_after_login_path
    end

    def dbc_conecta_return_page?
      Dbc::PanamaConectaVerification.login_enabled? && request.get? && !request.xhr?
    end

    def dbc_skip_survey_path
      return unless current_user && ENV["ONBOARDING_SURVEY_ID"].presence == questionnaire_for.id.to_s

      dbc_after_login_path || decidim.root_path
    end
  end
end
