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

      @conecta_email = conecta_email(identity)
      return refuse_conecta_email if email_taken?(@conecta_email)

      setup = oauth_hash.present? && !identity
      build_conecta_form(setup)
      return render "dbc/conecta/setup" if setup

      register_with_conecta
    end

    # Taken only from the provider response stored in the session at the callback, and only for a new account.
    def conecta_email(identity)
      verified_email if identity.nil? && PanamaConectaVerification.use_email?
    end

    def email_taken?(email)
      email.present? && current_organization.users.where(email:).or(current_organization.users.where(unconfirmed_email: email)).exists?
    end

    def refuse_conecta_email
      clear_pending_oauth_data!
      redirect_to new_user_session_path, alert: t("dbc.conecta.email_in_use")
    end

    def build_conecta_form(setup)
      attributes = form_params_from_pending_oauth
      attributes[:nickname] = suggested_nickname if setup
      attributes[:name] = attributes[:nickname].to_s
      attributes[:email] = @conecta_email if @conecta_email
      @form = form(Decidim::OmniauthRegistrationForm).from_params(attributes)
      @form.name = @form.nickname = @form.normalized_nickname if @form.nickname.present?
    end

    # The session already holds what sign-up needs, so the provider response is not kept in the cache.
    def store_pending_oauth_data!
      data = super
      Rails.cache.delete(raw_data_cache_key(pending_oauth_token)) if data[:provider] == "panama_conecta"
      data
    end

    def restore_raw_data_from_cache
      pending_oauth_data[:provider] == "panama_conecta" ? {} : super
    end

    def marker_in_use?(marker)
      Decidim::Verifications::Authorizations.new(organization: current_organization, name: PanamaConectaVerification::HANDLER_NAME).query.exists?(unique_id: marker)
    end

    def suggested_nickname
      "#{WORDS.sample}_#{COLORS.sample}#{SecureRandom.random_number(100_000)}"
    end

    def register_with_conecta
      email = @conecta_email
      Decidim::CreateOmniauthRegistration.call(@form, email) do
        on(:ok) do |user|
          # Core links an existing account with this email; undo that inside the organization lock's transaction.
          if email && !user.previously_new_record?
            refuse_conecta_email
            raise ActiveRecord::Rollback
          end

          finish_conecta_login(user)
        end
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
      session.delete(ConectaUnconfirmedPage::SESSION_KEY)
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
        next redirect_to(new_user_session_path, alert: t("dbc.conecta.unconfirmed.unavailable")) unless ConectaUnconfirmedPage.available_to?(user)

        ResendConectaConfirmation.call(user)
        user.update!(extended_data: user.extended_data.merge(RETURN_KEY => destination))
        session[ConectaUnconfirmedPage::SESSION_KEY] = ConectaUnconfirmedPage.session_data(user)
        redirect_to new_user_confirmation_path
      end
    end

    module Confirmation
      include PanamaConectaVerification::Grant

      private

      def check_conecta_confirmation
        return unless PanamaConectaVerification.login_only?

        token = params[:confirmation_token]
        user = current_organization.users.find_by(confirmation_token: token) if token.present?
        return if user && !user.deleted? && (user.identities.exists?(provider: "panama_conecta") || ConectaAccess.staff?(user))

        redirect_to new_user_session_path, alert: t("dbc.conecta.invalid_confirmation")
      end

      def after_confirmation_path_for(resource_name, resource)
        session.delete(ConectaUnconfirmedPage::SESSION_KEY)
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
