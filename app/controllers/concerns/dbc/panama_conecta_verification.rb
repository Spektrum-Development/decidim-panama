# frozen_string_literal: true

module Dbc
  module PanamaConectaVerification
    SESSION_KEY = "dbc.panama_conecta_verification"
    REGISTRATION_SESSION_KEY = "dbc.panama_conecta_registration"
    SESSION_LIFETIME = 15.minutes
    HANDLER_NAME = "panama_conecta_handler"

    module StartAuthorization
      def create
        return super unless handler_name == Dbc::PanamaConectaVerification::HANDLER_NAME && handler.unique_id.blank?

        enforce_permission_to(:create, :authorization, authorization: handler)

        session[Dbc::PanamaConectaVerification::SESSION_KEY] = {
          "user_id" => current_user.id,
          "started_at" => Time.current.to_i,
          "return_to" => redirect_url.presence || authorizations_path
        }

        # Preserve the POST and its Rails authenticity token through to OmniAuth's request phase.
        redirect_to "/users/auth/panama_conecta", status: :temporary_redirect
      end
    end

    # AIG does not return OmniAuth state. The session intent and user check gate the result to the
    # browser session that started verification; the remaining callback CSRF limitation is documented
    # in the README and must be resolved before production use.
    module OmniauthCallback
      # rubocop:disable Decidim/EnforcePermissionTo -- the pending session intent binds this callback to the signed-in user
      def create
        intent = session.delete(Dbc::PanamaConectaVerification::SESSION_KEY)
        unless intent
          auth_hash = request.env["omniauth.auth"]
          if auth_hash&.provider == "panama_conecta"
            context = registration_verification_context(auth_hash)
            if context
              session[Dbc::PanamaConectaVerification::REGISTRATION_SESSION_KEY] = context
            else
              session.delete(Dbc::PanamaConectaVerification::REGISTRATION_SESSION_KEY)
            end
          end

          response = super
          complete_registration_verification
          return response
        end

        intent = intent.with_indifferent_access
        return fail_verification(intent[:return_to]) unless valid_intent?(intent)

        auth_hash = request.env["omniauth.auth"]
        marker = verification_marker_from(auth_hash)
        return fail_verification(intent[:return_to]) unless marker

        unless current_user.extended_data.with_indifferent_access[:panama_conecta_marker] == marker
          current_user.update!(
            extended_data: current_user.extended_data.merge("panama_conecta_marker" => marker)
          )
        end

        authorize_current_user(intent[:return_to])
      end

      def failure
        intent = session.delete(Dbc::PanamaConectaVerification::SESSION_KEY)
        unless intent
          session.delete(Dbc::PanamaConectaVerification::REGISTRATION_SESSION_KEY) if params[:strategy] == "panama_conecta"
          return super
        end

        fail_verification(intent.with_indifferent_access[:return_to])
      end
      # rubocop:enable Decidim/EnforcePermissionTo

      private

      def registration_verification_context(auth_hash)
        marker = verification_marker_from(auth_hash)
        return unless marker

        {
          "uid" => auth_hash.uid.to_s,
          "marker" => marker,
          "started_at" => Time.current.to_i
        }
      end

      def complete_registration_verification
        context = session[Dbc::PanamaConectaVerification::REGISTRATION_SESSION_KEY]
        return unless context

        context = context.with_indifferent_access
        if context[:started_at].to_i + Dbc::PanamaConectaVerification::SESSION_LIFETIME <= Time.current.to_i
          session.delete(Dbc::PanamaConectaVerification::REGISTRATION_SESSION_KEY)
          return
        end

        user = current_user
        return unless user

        session.delete(Dbc::PanamaConectaVerification::REGISTRATION_SESSION_KEY)
        return unless user.organization == current_organization
        return unless user.identities.exists?(provider: "panama_conecta", uid: context[:uid])

        unless user.extended_data.with_indifferent_access[:panama_conecta_marker] == context[:marker]
          user.update!(extended_data: user.extended_data.merge("panama_conecta_marker" => context[:marker]))
        end

        grant_panama_conecta_authorization(user)
      end

      def grant_panama_conecta_authorization(user)
        handler = Decidim::AuthorizationHandler.handler_for(
          Dbc::PanamaConectaVerification::HANDLER_NAME,
          user:
        )
        return unless handler

        Decidim::Verifications::AuthorizeUser.call(handler, user.organization) do
          on(:invalid) do
            Rails.logger.error "Panamá Conecta member verification failed"
          end
        end
      end

      def valid_intent?(intent)
        current_user.present? && current_user.id == intent[:user_id].to_i &&
          current_user.organization == current_organization &&
          intent[:started_at].to_i.positive? &&
          intent[:started_at].to_i + Dbc::PanamaConectaVerification::SESSION_LIFETIME > Time.current.to_i
      end

      def verification_marker_from(auth_hash)
        return unless auth_hash && auth_hash.provider == "panama_conecta"

        raw_info = auth_hash.extra&.raw_info
        marker = raw_info&.[]("verification_marker") || raw_info&.[](:verification_marker)
        marker if marker.is_a?(String) && marker.match?(/\A[0-9a-f]{64}\z/)
      end

      def authorize_current_user(return_to)
        handler = Decidim::AuthorizationHandler.handler_for(
          Dbc::PanamaConectaVerification::HANDLER_NAME,
          user: current_user
        )
        return fail_verification(return_to) unless handler

        outcome = nil
        Decidim::Verifications::AuthorizeUser.call(handler, current_organization) do
          on(:ok) { outcome = :ok }
          on(:transferred) { outcome = :ok }
          on(:invalid) { outcome = :invalid }
        end

        if outcome == :ok
          redirect_to return_to, notice: I18n.t("authorizations.create.success", scope: "decidim.verifications")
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
