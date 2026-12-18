# frozen_string_literal: true

module Dbc
  # A command to change the email of an unconfirmed participant.
  class ChangeConectaEmail < Decidim::Command
    def initialize(user, email, page, organization)
      @user = user
      @email = email
      @page = page
      @organization = organization
    end

    def call
      result = @user.with_lock do
        next :expired unless ConectaUnconfirmedPage.open_for?(@user, @page, @organization)
        next :invalid if @email.match?(/[[:space:]\p{Cc}\p{Cf}]/)
        next :wait if @user.extended_data[ConectaUnconfirmedPage::EMAIL_CHANGED_KEY].to_f > 5.minutes.ago.to_f

        change_email
      end

      broadcast(result)
    end

    private

    def change_email
      if save_email
        @user.resend_confirmation_instructions
      else
        @user.restore_attributes
        return :invalid if @user.errors.details[:email].any? { |detail| detail[:error] != :taken }
      end
      @user.update!(extended_data: @user.extended_data.merge(ConectaUnconfirmedPage::EMAIL_CHANGED_KEY => Time.current.to_f))
      :ok
    end

    def save_email
      @user.skip_reconfirmation!
      # Resetting the token invalidates the link sent to the previous email.
      @user.transaction(requires_new: true) { @user.update(email: @email, unconfirmed_email: nil, confirmation_token: nil) }
    rescue ActiveRecord::RecordNotUnique
      false
    end
  end
end
