# frozen_string_literal: true

module Dbc
  module ConectaRegistration
    include PanamaConectaVerification::Grant

    WORDS = %w(colibri tucan delfin jaguar bambu coral ceiba quetzal orquidea mariposa tortuga cascada).freeze
    COLORS = %w(azul verde turquesa violeta coral naranja celeste).freeze
    RETURN_KEY = "conecta_confirmation_path"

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
        destination = stored_location_for(:user) || user.extended_data[RETURN_KEY]
        destination = decidim.root_path unless destination.to_s.match?(%r{\A/(?!/)[^\\[:space:][:cntrl:]]*\z})
        ResendConectaConfirmation.call(user)
        user.update!(extended_data: user.extended_data.merge(RETURN_KEY => destination))
        session["conecta_unconfirmed"] = {
          "user_id" => user.id,
          "signed_in_at" => Time.current.to_i,
          "confirmation_token" => user.confirmation_token,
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
        render_conecta_unconfirmed(user)
      end

      def create
        user = conecta_unconfirmed_user
        return super unless user || params[:conecta]
        return conecta_page_expired unless user && valid_form_token?

        email = params.dig(:user, :email).to_s.strip.downcase
        return change_conecta_email(user, email) if email.present? && email != user.email

        ResendConectaConfirmation.call(user) do
          on(:ok) { redirect_to new_user_confirmation_path, notice: t("dbc.conecta.unconfirmed.resent") }
          on(:invalid) { redirect_to new_user_confirmation_path, alert: t("dbc.conecta.unconfirmed.wait") }
        end
      end
      # rubocop:enable Decidim/EnforcePermissionTo

      private

      def conecta_page_expired
        redirect_to new_user_session_path, alert: t("dbc.conecta.unconfirmed.expired")
      end

      def valid_form_token?
        ActiveSupport::SecurityUtils.secure_compare(params[:conecta].to_s, session["conecta_unconfirmed"]["form_token"].to_s)
      end

      def conecta_unconfirmed_user
        pending = session["conecta_unconfirmed"]
        return unless pending.is_a?(Hash) && pending["signed_in_at"].to_i + PanamaConectaVerification::SESSION_LIFETIME > Time.current.to_i

        user = current_organization.users.find_by(id: pending["user_id"], confirmation_token: pending["confirmation_token"])
        user unless user.nil? || user.confirmed? || user.deleted? || user.blocked? || ConectaAccess.staff?(user)
      end

      def change_conecta_email(user, email)
        changed = user.with_lock do
          next if user.confirmed? || user.confirmation_token != session["conecta_unconfirmed"]["confirmation_token"]

          user.skip_reconfirmation!
          # A new token, so the link sent to the previous address stops working.
          user.update(email:, unconfirmed_email: nil, confirmation_token: nil)
        end
        return conecta_page_expired if changed.nil?

        unless changed
          self.resource = user
          return render_conecta_unconfirmed(user, :unprocessable_content)
        end

        user.resend_confirmation_instructions
        redirect_to new_user_session_path, notice: t("dbc.conecta.unconfirmed.changed")
      end

      def render_conecta_unconfirmed(user, status = :ok)
        local, domain = user.email_in_database.split("@")
        name, tld = domain.to_s.split(/(?=\.[^.]*\z)/)
        @masked_email = "#{conecta_mask(local)}@#{conecta_mask(name)}#{tld}"
        @form_token = session["conecta_unconfirmed"]["form_token"]
        render "dbc/conecta/unconfirmed", status:
      end

      def conecta_mask(text)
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
