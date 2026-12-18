# frozen_string_literal: true

module Dbc
  # "Check your email" page of the confirmations controller for a participant who returns unconfirmed from Panamá Conecta.
  module ConectaUnconfirmedPage
    SESSION_KEY = "conecta_unconfirmed"
    EMAIL_CHANGED_KEY = "conecta_email_changed_at"

    def self.available_to?(user)
      !(user.deleted? || user.blocked? || ConectaAccess.staff?(user))
    end

    def self.confirmation_digest(token)
      Devise.token_generator.digest(Decidim::User, :confirmation_token, token) if token.present?
    end

    # The session keeps only a digest, so it never carries a working confirmation link.
    def self.session_data(user)
      {
        "user_id" => user.id,
        "signed_in_at" => Time.current.to_f,
        "confirmation_digest" => confirmation_digest(user.confirmation_token),
        "form_token" => SecureRandom.hex(16)
      }
    end

    # The page closes when its link is replaced or the address changes after it was opened.
    def self.open_for?(user, page, organization)
      digest = page["confirmation_digest"].to_s
      digest.present? &&
        ActiveSupport::SecurityUtils.secure_compare(confirmation_digest(user.confirmation_token).to_s, digest) &&
        user.organization == organization &&
        !user.confirmed? &&
        available_to?(user) &&
        page["signed_in_at"].to_f > user.extended_data[EMAIL_CHANGED_KEY].to_f
    end

    # rubocop:disable Decidim/EnforcePermissionTo -- open only to the browser that has just returned from Panamá Conecta
    def new
      user = unconfirmed_page_user
      return super unless user

      self.resource = resource_class.new
      render_unconfirmed_page(user)
    end

    def create
      params.delete(:user) unless params[:user].is_a?(ActionController::Parameters)
      email = submitted_email
      user = unconfirmed_page_user
      unless user || params[:form_token]
        user = user_by_email(email)
        return user ? resend_from_ordinary_form(user) : super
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

    def unconfirmed_page_user
      session.delete(SESSION_KEY) if user_signed_in?
      page = session[SESSION_KEY]
      return unless page.is_a?(Hash) && page["signed_in_at"].to_i + PanamaConectaVerification::SESSION_LIFETIME > Time.current.to_i

      user = current_organization.users.find_by(id: page["user_id"])
      user if user && unconfirmed_page_open_for?(user)
    end

    def unconfirmed_page_open_for?(user)
      ConectaUnconfirmedPage.open_for?(user, session[SESSION_KEY], current_organization)
    end

    def valid_form_token?
      ActiveSupport::SecurityUtils.secure_compare(params[:form_token].to_s, session[SESSION_KEY]["form_token"].to_s)
    end

    def submitted_email
      params.dig(:user, :email).to_s.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "").downcase
    end

    def user_by_email(email)
      return if email.blank?

      current_organization.users.find_by(unconfirmed_email: email) || current_organization.users.find_by(email:)
    end

    # Answers as Devise does for any address, whether or not an email was sent.
    def resend_from_ordinary_form(user)
      ResendConectaConfirmation.call(user)
      self.resource = user
      successfully_sent?(resource)
      respond_with({}, location: after_resending_confirmation_instructions_path_for(resource_name))
    end

    def resend_on_unconfirmed_page(user)
      user.with_lock do
        next reject_expired_page unless unconfirmed_page_open_for?(user)

        ResendConectaConfirmation.call(user) do
          on(:ok) do
            session[SESSION_KEY] = session[SESSION_KEY].merge("confirmation_digest" => ConectaUnconfirmedPage.confirmation_digest(user.confirmation_token))
            redirect_to new_user_confirmation_path, notice: t("dbc.conecta.unconfirmed.resent")
          end
          on(:invalid) { redirect_to new_user_confirmation_path, alert: t("dbc.conecta.unconfirmed.wait") }
        end
      end
    end

    def change_conecta_email(user, email)
      ChangeConectaEmail.call(user, email, session[SESSION_KEY], current_organization) do
        on(:ok) do
          session.delete(SESSION_KEY)
          redirect_to new_user_session_path, notice: t("dbc.conecta.unconfirmed.changed")
        end
        on(:wait) { redirect_to new_user_confirmation_path, alert: t("dbc.conecta.unconfirmed.wait") }
        on(:invalid) do
          self.resource = resource_class.new(email:)
          resource.errors.add(:email, t("dbc.conecta.unconfirmed.refused"))
          render_unconfirmed_page(user, :unprocessable_content)
        end
        on(:expired) { reject_expired_page }
      end
    end

    def reject_expired_page
      redirect_to new_user_session_path, alert: t("dbc.conecta.unconfirmed.expired")
    end

    def render_unconfirmed_page(user, status = :ok)
      @email = user.email_in_database
      @form_token = session[SESSION_KEY]["form_token"]
      render "dbc/conecta/unconfirmed", status:
    end
  end
end
