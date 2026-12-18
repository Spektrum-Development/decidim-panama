# frozen_string_literal: true

module Dbc
  # Sends the confirmation email again, at most once every five minutes and never to a blocked or deleted account.
  class ResendConectaConfirmation < Decidim::Command
    def initialize(user)
      @user = user
    end

    def call
      sent = @user.with_lock do
        next false if @user.blocked? || @user.deleted? || @user.confirmation_sent_at&.after?(5.minutes.ago)

        # With confirm_within a new token, so this date cannot extend the period of the previous link.
        @user.confirmation_token = nil if @user.class.confirm_within
        # Devise keeps the date of the first email when it reuses the token and saves this one while sending.
        @user.confirmation_sent_at = Time.current
        @user.resend_confirmation_instructions
        true
      end

      broadcast(sent ? :ok : :invalid)
    end
  end
end
