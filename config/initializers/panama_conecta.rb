# frozen_string_literal: true

require "omniauth"
require "omniauth/strategies/panama_conecta"
require "dbc/panama_conecta/quiet_verification_pages"

if ENV["CONECTA_CLIENT_ID"].present? &&
   ENV["CONECTA_CLIENT_TOKEN"].present?
  OmniAuth.config.logger = Rails.logger
  Rails.application.config.middleware.insert_before 0, Dbc::PanamaConecta::QuietVerificationPages

  Rails.application.config.middleware.use OmniAuth::Builder do
    provider :panama_conecta,
             ENV.fetch("CONECTA_CLIENT_ID"),
             ENV.fetch("CONECTA_CLIENT_TOKEN"),
             client_token: ENV.fetch("CONECTA_CLIENT_TOKEN"),
             client_domain: ENV.fetch("CONECTA_CLIENT_DOMAIN", nil),
             full_host: ENV["CONECTA_CLIENT_DOMAIN"]&.delete_suffix("/"),
             client_options: {
               site: ENV.fetch("CONECTA_SITE")
             },
             api_site: ENV.fetch("CONECTA_API_SITE"),
             app_type: ENV.fetch("CONECTA_APP_TYPE", "web")
  end

  # Decidim dispatches verification callbacks only for enabled providers.
  Decidim.omniauth_providers[:panama_conecta] = {
    enabled: true,
    icon_path: "media/images/panama_conecta-blanco.png"
  }

  # Generic verification method using panama contacts
  Decidim::Verifications.register_workflow(:panama_conecta_handler) do |workflow|
    workflow.form = "PanamaConectaHandler"
    workflow.expires_in = 1.month
  end

  Rails.application.config.to_prepare do
    Decidim::Authorization.prepend(Dbc::PanamaConectaAuthorizationTimestamps) unless Decidim::Authorization.ancestors.include?(Dbc::PanamaConectaAuthorizationTimestamps)
    unless Decidim::Verifications::AuthorizationsController.ancestors.include?(Dbc::PanamaConectaVerification::StartAuthorization)
      Decidim::Verifications::AuthorizationsController.prepend(Dbc::PanamaConectaVerification::StartAuthorization)
    end
    unless Decidim::Devise::OmniauthRegistrationsController.ancestors.include?(Dbc::PanamaConectaVerification::OmniauthCallback)
      Decidim::Devise::OmniauthRegistrationsController.prepend(Dbc::PanamaConectaVerification::OmniauthCallback)
    end
  end
end
