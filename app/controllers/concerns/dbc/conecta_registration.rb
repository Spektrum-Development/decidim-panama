# frozen_string_literal: true

module Dbc
  module ConectaRegistration
    include PanamaConectaVerification::Grant

    WORDS = %w(colibri tucan delfin jaguar bambu coral ceiba quetzal orquidea mariposa tortuga cascada).freeze
    COLORS = %w(azul verde turquesa violeta coral naranja celeste).freeze
    RETURN_KEY = "conecta_confirmation_path"

    def self.confirmation_digest(token)
      Devise.token_generator.digest(Decidim::User, :confirmation_token, token) if token.present?
    end

    def self.unconfirmed_page_allowed?(user)
      !(user.deleted? || user.blocked? || ConectaAccess.staff?(user))
    end

    # rubocop:disable Decidim/EnforcePermissionTo -- public authentication callback
    def create
      return super if session[PanamaConectaVerification::SESSION_KEY]

      unless pending_oauth_data&.dig(:provider) == "panama_conecta"
        return head :not_found if PanamaConectaVerification.login_only?

        return super
      end
      return head :not_found unless PanamaConectaVerification.login_enabled?

      marker = pending_oauth_data[:uid]
      return head :unprocessable_content unless marker.to_s.match?(/\A[0-9a-f]{64}\z/)

      if oauth_hash.present?
        prepare_conecta_registration(marker)
      else
        # Decidim persists a new user before its identity. Serialize final submissions
        # so a double submit cannot leave an extra user without an identity.
        current_organization.with_lock { prepare_conecta_registration(marker) }
      end
    end
    # rubocop:enable Decidim/EnforcePermissionTo

    protected

    # The saved language wins over the language of the page the participant returns to.
    def after_sign_in_path_for(user)
      path = super
      available_locales.include?(user.locale) ? canonical_url(path, user.locale) : path
    end

    private

    def prepare_conecta_registration(marker)
      identity = Decidim::Identity.find_by(organization: current_organization, provider: "panama_conecta", uid: marker)
      return redirect_to(new_user_session_path, alert: t("dbc.conecta.deleted")) if identity&.user&.deleted_at

      return redirect_to(new_user_session_path, alert: t("dbc.conecta.in_use")) if !identity && marker_in_use?(marker)

      setup = oauth_hash.present? && !identity
      build_conecta_form(setup)
      return render "dbc/conecta/setup" if setup

      register_with_conecta
    end

    def build_conecta_form(setup)
      attributes = form_params_from_pending_oauth
      attributes[:nickname] = suggested_nickname if setup
      attributes[:name] = attributes[:nickname].to_s
      @form = form(Decidim::OmniauthRegistrationForm).from_params(attributes)
      @form.name = @form.nickname = @form.normalized_nickname if @form.nickname.present?
    end

    def marker_in_use?(marker)
      Decidim::Verifications::Authorizations.new(organization: current_organization, name: PanamaConectaVerification::HANDLER_NAME).query.exists?(unique_id: marker)
    end

    def suggested_nickname
      "#{WORDS.sample}_#{COLORS.sample}#{SecureRandom.random_number(100_000)}"
    end

    def register_with_conecta
      Decidim::CreateOmniauthRegistration.call(@form, nil) do
        on(:ok) { |user| finish_conecta_login(user) }
        on(:invalid) do
          @form.errors.add(:nickname, :blank) if @form.nickname.blank?
          render "dbc/conecta/setup", status: :unprocessable_content
        end
        on(:add_tos_errors) do
          @form.valid_tos?
          render "dbc/conecta/setup", status: :unprocessable_content
        end
        on(:error) do |user|
          flash.now[:alert] = user.errors.full_messages.to_sentence
          render "dbc/conecta/setup", status: :unprocessable_content
        end
      end
    end

    def finish_conecta_login(user)
      clear_pending_oauth_data!
      session.delete("conecta_unconfirmed")
      user.update(locale: current_locale) if user.locale.blank?
      if user.active_for_authentication? && user.confirmed?
        grant_panama_conecta_authorization(user, @form.uid, current_organization)
        sign_in_and_redirect user, event: :authentication, two_factor: (:bypassed if bypass_two_factor?)
      elsif user.confirmed?
        redirect_to new_user_session_path, alert: t("devise.failure.#{user.inactive_message}")
      else
        open_unconfirmed_page(user)
      end
    end

    def open_unconfirmed_page(user)
      destination = stored_location_for(:user) || user.extended_data[RETURN_KEY]
      destination = decidim.root_path unless destination.to_s.match?(%r{\A/(?!/)[^\\[:space:][:cntrl:]]*\z})
      user.with_lock do
        next redirect_to(new_user_session_path, alert: t("dbc.conecta.unconfirmed.unavailable")) unless ConectaRegistration.unconfirmed_page_allowed?(user)

        ResendConectaConfirmation.call(user)
        user.update!(extended_data: user.extended_data.merge(RETURN_KEY => destination))
        session["conecta_unconfirmed"] = {
          "user_id" => user.id,
          "signed_in_at" => Time.current.to_f,
          "confirmation_digest" => ConectaRegistration.confirmation_digest(user.confirmation_token),
          "form_token" => SecureRandom.hex(16)
        }
        redirect_to new_user_confirmation_path
      end
    end

    module Confirmation
      include PanamaConectaVerification::Grant

      # rubocop:disable Decidim/EnforcePermissionTo -- open only to the browser that has just returned from Panamá Conecta
      def new
        user = conecta_unconfirmed_user
        return super unless user

        self.resource = resource_class.new
        render_unconfirmed_page(user)
      end

      def create
        params.delete(:user) unless params[:user].is_a?(ActionController::Parameters)
        email = params.dig(:user, :email).to_s.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "").downcase
        user = conecta_unconfirmed_user
        unless user || params[:form_token]
          user = user_by_email(email)
          return user ? resend_with_limit(user) : super
        end
        return reject_expired_page unless user && valid_form_token?
        return change_conecta_email(user, email) if email.present? && email != user.email.downcase

        resend_on_unconfirmed_page(user)
      end

      def show
        token = params[:confirmation_token]
        user = resource_class.find_first_by_auth_conditions(confirmation_token: token) if token.present?
        return super unless user

        # Devise looks the token up again under the lock, so a link replaced by an email change no longer confirms.
        user.with_lock do
          check_conecta_confirmation
          super unless performed?
        end
      end
      # rubocop:enable Decidim/EnforcePermissionTo

      private

      def reject_expired_page
        redirect_to new_user_session_path, alert: t("dbc.conecta.unconfirmed.expired")
      end

      def valid_form_token?
        ActiveSupport::SecurityUtils.secure_compare(params[:form_token].to_s, session["conecta_unconfirmed"]["form_token"].to_s)
      end

      def user_by_email(email)
        return if email.blank?

        current_organization.users.find_by(unconfirmed_email: email) || current_organization.users.find_by(email:)
      end

      # Answers as Devise does for any address, whether or not an email was sent.
      def resend_with_limit(user)
        ResendConectaConfirmation.call(user)
        self.resource = user
        successfully_sent?(resource)
        respond_with({}, location: after_resending_confirmation_instructions_path_for(resource_name))
      end

      def conecta_unconfirmed_user
        session.delete("conecta_unconfirmed") if user_signed_in?
        pending = session["conecta_unconfirmed"]
        return unless pending.is_a?(Hash) && pending["signed_in_at"].to_i + PanamaConectaVerification::SESSION_LIFETIME > Time.current.to_i

        user = current_organization.users.find_by(id: pending["user_id"])
        user if user && awaiting_conecta_confirmation?(user)
      end

      def awaiting_conecta_confirmation?(user)
        pending = session["conecta_unconfirmed"]
        digest = pending["confirmation_digest"].to_s
        digest.present? && ActiveSupport::SecurityUtils.secure_compare(ConectaRegistration.confirmation_digest(user.confirmation_token).to_s, digest) &&
          user.organization == current_organization && !user.confirmed? && ConectaRegistration.unconfirmed_page_allowed?(user) &&
          pending["signed_in_at"].to_f > user.extended_data["conecta_email_changed_at"].to_f
      end

      def resend_on_unconfirmed_page(user)
        user.with_lock do
          next reject_expired_page unless awaiting_conecta_confirmation?(user)

          ResendConectaConfirmation.call(user) do
            on(:ok) do
              session["conecta_unconfirmed"] = session["conecta_unconfirmed"].merge("confirmation_digest" => ConectaRegistration.confirmation_digest(user.confirmation_token))
              redirect_to new_user_confirmation_path, notice: t("dbc.conecta.unconfirmed.resent")
            end
            on(:invalid) { redirect_to new_user_confirmation_path, alert: t("dbc.conecta.unconfirmed.wait") }
          end
        end
      end

      def change_conecta_email(user, email)
        result = user.with_lock do
          next :expired unless awaiting_conecta_confirmation?(user)
          next :refused if email.match?(/[[:space:]\p{Cc}\p{Cf}]/)
          next :wait if user.extended_data["conecta_email_changed_at"].to_f > 5.minutes.ago.to_f

          take_conecta_email(user, email)
        end

        case result
        when :changed
          session.delete("conecta_unconfirmed")
          redirect_to new_user_session_path, notice: t("dbc.conecta.unconfirmed.changed")
        when :wait
          redirect_to new_user_confirmation_path, alert: t("dbc.conecta.unconfirmed.wait")
        when :refused
          self.resource = resource_class.new(email:)
          resource.errors.add(:email, t("dbc.conecta.unconfirmed.refused"))
          render_unconfirmed_page(user, :unprocessable_content)
        else
          reject_expired_page
        end
      end

      # An address taken by another account gets the same answer as a free one.
      def take_conecta_email(user, email)
        if save_conecta_email(user, email)
          user.resend_confirmation_instructions
        else
          user.restore_attributes
          return :refused if user.errors.details[:email].any? { |detail| detail[:error] != :taken }
        end
        user.update!(extended_data: user.extended_data.merge("conecta_email_changed_at" => Time.current.to_f))
        :changed
      end

      def save_conecta_email(user, email)
        user.skip_reconfirmation!
        # A new token, so the link sent to the previous address stops working.
        user.transaction(requires_new: true) { user.update(email:, unconfirmed_email: nil, confirmation_token: nil) }
      rescue ActiveRecord::RecordNotUnique
        false
      end

      def render_unconfirmed_page(user, status = :ok)
        local, domain = user.email_in_database.split("@")
        name, tld = domain.to_s.split(/(?=\.[^.]*\z)/)
        @masked_email = "#{mask_email_part(local)}@#{mask_email_part(name)}#{tld}"
        @form_token = session["conecta_unconfirmed"]["form_token"]
        render "dbc/conecta/unconfirmed", status:
      end

      def mask_email_part(text)
        text.to_s[0].to_s + ("*" * [text.to_s.size - 1, 1].max)
      end

      def check_conecta_confirmation
        return unless PanamaConectaVerification.login_only?

        token = params[:confirmation_token]
        user = current_organization.users.find_by(confirmation_token: token) if token.present?
        return if user && !user.deleted? && (user.identities.exists?(provider: "panama_conecta") || ConectaAccess.staff?(user))

        redirect_to new_user_session_path, alert: t("dbc.conecta.invalid_confirmation")
      end

      def after_confirmation_path_for(resource_name, resource)
        session.delete("conecta_unconfirmed")
        return super unless resource.organization == current_organization

        path = resource.extended_data[RETURN_KEY]
        return super unless path

        identity = resource.identities.find_by(provider: "panama_conecta")
        return super unless identity

        resource.update!(extended_data: resource.extended_data.except(RETURN_KEY))
        grant_panama_conecta_authorization(resource, identity.uid, current_organization)
        super
        path
      end
    end
  end
end
