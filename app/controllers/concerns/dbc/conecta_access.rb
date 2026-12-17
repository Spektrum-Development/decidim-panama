# frozen_string_literal: true

module Dbc
  module ConectaAccess
    def self.staff?(user)
      return false unless user
      return true if user.admin?

      action = Decidim::PermissionAction.new(scope: :public, action: :read, subject: :admin_dashboard)
      Decidim::Admin::Permissions.new(user, action, current_organization: user.organization).permissions.allowed?
    rescue Decidim::PermissionAction::PermissionNotSetError
      false
    end

    def self.participant?(user)
      (PanamaConectaVerification.login_only? || user.identities.exists?(provider: "panama_conecta")) && !staff?(user)
    end

    # rubocop:disable Decidim/EnforcePermissionTo -- organization predicates and public login form
    module Organization
      def sign_up_enabled?
        !PanamaConectaVerification.login_only? && super
      end

      def sign_in_enabled?
        !PanamaConectaVerification.login_only? && super
      end

      def enabled_omniauth_providers
        PanamaConectaVerification.login_only? ? super.slice(:panama_conecta) : super
      end
    end

    module Sessions
      def new
        return super unless request.path_parameters[:staff]

        self.resource = resource_class.new
        render "dbc/conecta/staff"
      end

      # rubocop:enable Decidim/EnforcePermissionTo

      private

      def check_sign_in_enabled
        return super unless request.path_parameters[:staff]

        email = params.dig(:user, :email).to_s.strip.downcase
        return if ConectaAccess.staff?(current_organization.users.find_by(email:))

        redirect_to "/staff/sign_in", alert: t("devise.failure.invalid", authentication_keys: "email")
      end
    end

    module Passwords
      private

      def check_sign_in_enabled
        return super unless PanamaConectaVerification.login_only?
        return if action_name == "new"

        user = password_owner
        return if user&.organization == current_organization && ConectaAccess.staff?(user)

        redirect_to "/staff/sign_in", notice: t("devise.passwords.send_paranoid_instructions")
      end

      def password_owner
        case action_name
        when "create"
          current_organization.users.find_by(email: params.dig(:user, :email).to_s.strip.downcase)
        when "edit", "update"
          token = action_name == "edit" ? params[:reset_password_token] : params.dig(:user, :reset_password_token)
          resource_class.with_reset_password_token(token) if token.present?
        else
          current_user
        end
      end
    end

    module Invitations
      private

      def check_staff_invitation
        return unless PanamaConectaVerification.login_only?

        token = action_name == "update" ? params.dig(:user, :invitation_token) : params[:invitation_token]
        user = resource_class.find_by_invitation_token(token, true) if token.present?
        return if user&.organization == current_organization && ConectaAccess.staff?(user)

        head :not_found
      end
    end

    module Account
      private

      def account_params
        return super unless ConectaAccess.participant?(current_user)

        attributes = super.slice("nickname", "email", "locale", "about")
        attributes["name"] = attributes["nickname"] = attributes["nickname"].to_s.downcase
        attributes["email"] ||= current_user.email
        attributes
      end
    end

    module AccountForm
      private

      def validate_old_password
        return if password.blank? && ConectaAccess.participant?(current_user)

        super
      end
    end

    module Deletion
      private

      def destroy_user_identities
        unless PanamaConectaVerification.retain_identity?
          Decidim::Verifications::Authorizations.new(organization: current_user.organization, user: current_user,
                                                     name: PanamaConectaVerification::HANDLER_NAME).query.destroy_all
          current_user.update!(extended_data: current_user.extended_data.except("panama_conecta_marker"))
          return super
        end

        current_user.identities.where.not(provider: "panama_conecta").find_each(&:destroy)
      end
    end
  end
end
