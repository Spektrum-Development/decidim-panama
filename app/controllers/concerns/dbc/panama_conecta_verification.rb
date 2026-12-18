# frozen_string_literal: true

module Dbc
  module PanamaConectaVerification
    SESSION_KEY = "dbc.panama_conecta_verification"
    SESSION_LIFETIME = 15.minutes
    HANDLER_NAME = "panama_conecta_handler"

    def self.login_enabled?
      login_only? || enabled?("CONECTA_LOGIN_ENABLED")
    end

    def self.login_only?
      enabled?("CONECTA_LOGIN_ONLY")
    end

    def self.standalone?
      enabled?("CONECTA_VERIFICATION_ENABLED", "true")
    end

    def self.use_email?
      enabled?("CONECTA_USE_EMAIL")
    end

    def self.retain_identity?
      enabled?("CONECTA_RETAIN_IDENTITY_ON_DELETE", "true")
    end

    def self.enabled?(key, default = "false")
      ActiveModel::Type::Boolean.new.cast(ENV.fetch(key, default))
    end

    module StartAuthorization
      private

      def unauthorized_methods
        return super if PanamaConectaVerification.standalone?

        super.reject { |workflow| workflow.key.to_s == HANDLER_NAME }
      end

      def valid_handler
        return head :not_found if handler_name == HANDLER_NAME && !PanamaConectaVerification.standalone?

        super
      end

      public

      def create
        return super unless handler_name == Dbc::PanamaConectaVerification::HANDLER_NAME

        # The authorization is selected by the authenticated user, so this lookup cannot cross organizations.
        authorization = Decidim::Authorization.find_by(user: current_user, name: handler_name) # rubocop:disable Decidim/OrganizationScopedFinder
        return super if authorization&.granted? && authorization.unique_id == handler.unique_id

        enforce_permission_to(:create, :authorization, authorization: handler)

        session[Dbc::PanamaConectaVerification::SESSION_KEY] = {
          "user_id" => current_user.id,
          "started_at" => Time.current.to_i,
          "return_to" => redirect_url.presence || authorizations_path
        }

        render template: "decidim/verifications/authorizations/panama_conecta"
      end
    end

    module Grant
      private

      def grant_panama_conecta_authorization(user, marker, organization)
        previous_extended_data = user.extended_data.deep_dup
        outcome = nil

        begin
          user.update!(extended_data: previous_extended_data.merge("panama_conecta_marker" => marker)) unless
            previous_extended_data.with_indifferent_access[:panama_conecta_marker] == marker

          handler = Decidim::AuthorizationHandler.handler_for(
            Dbc::PanamaConectaVerification::HANDLER_NAME,
            user:
          )
          return unless handler

          Decidim::Verifications::AuthorizeUser.call(handler, organization) do
            on(:ok) { outcome = :ok }
            on(:transferred) { outcome = :ok }
            on(:invalid) { outcome = handler.unique? ? :invalid : :duplicate }
          end
        ensure
          user.update!(extended_data: previous_extended_data) if outcome != :ok && user.extended_data != previous_extended_data
        end

        Rails.logger.error "Panamá Conecta member verification failed" if [:invalid, :duplicate].include?(outcome)
        outcome
      end
    end

    # AIG does not return OmniAuth state. The session intent and user check gate the result to the
    # browser session that started verification; the remaining callback CSRF limitation is documented
    # in the README and must be resolved before production use.
    module OmniauthCallback
      include Grant

      # rubocop:disable Decidim/EnforcePermissionTo -- the pending session intent binds this callback to the signed-in user
      def create
        intent = session.delete(Dbc::PanamaConectaVerification::SESSION_KEY)
        return super unless intent
        return head :not_found unless PanamaConectaVerification.standalone?

        intent = intent.with_indifferent_access
        return fail_verification(intent[:return_to]) unless valid_intent?(intent)

        auth_hash = request.env["omniauth.auth"]
        marker = verification_marker_from(auth_hash)
        return fail_verification(intent[:return_to]) unless marker

        authorize_current_user(intent[:return_to], marker)
      end

      def failure
        intent = session.delete(Dbc::PanamaConectaVerification::SESSION_KEY)
        return super unless intent

        fail_verification(intent.with_indifferent_access[:return_to])
      end
      # rubocop:enable Decidim/EnforcePermissionTo

      private

      def valid_intent?(intent)
        current_user.present? && current_user.id == intent[:user_id].to_i &&
          current_user.organization == current_organization &&
          intent[:started_at].to_i.positive? &&
          intent[:started_at].to_i + Dbc::PanamaConectaVerification::SESSION_LIFETIME > Time.current.to_i
      end

      def verification_marker_from(auth_hash)
        return unless auth_hash && auth_hash.provider == "panama_conecta"

        marker = auth_hash.uid
        marker if marker.is_a?(String) && marker.match?(/\A[0-9a-f]{64}\z/)
      end

      def authorize_current_user(return_to, marker)
        identity = Decidim::Identity.find_by(organization: current_organization, provider: "panama_conecta", uid: marker)
        return fail_verification(return_to) if identity && identity.user != current_user

        outcome = grant_panama_conecta_authorization(current_user, marker, current_organization)

        if outcome == :ok
          redirect_to return_to, notice: I18n.t("authorizations.create.success", scope: "decidim.verifications")
        elsif outcome == :duplicate
          redirect_to return_to, alert: I18n.t("dbc.panama_conecta_verification.already_used")
        else
          redirect_to return_to, alert: I18n.t("authorizations.create.error", scope: "decidim.verifications")
        end
      end

      def fail_verification(return_to)
        redirect_to return_to.presence || "/#{I18n.locale}/authorizations",
                    alert: I18n.t("dbc.panama_conecta_verification.failed")
      end
    end
  end
end
