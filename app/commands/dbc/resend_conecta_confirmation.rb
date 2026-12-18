# frozen_string_literal: true

module Dbc
  # A command to resend the confirmation email, at most once every five minutes.
  class ResendConectaConfirmation < Decidim::Command
    def initialize(user)
      @user = user
    end

    def call
      sent = @user.with_lock do
        next false if @user.blocked? || @user.deleted? || @user.confirmation_sent_at&.after?(5.minutes.ago)

        # Devise would reuse the token and extend an expired link.
        @user.confirmation_token = nil if @user.class.confirm_within
        # Devise does not update this date when it reuses the token.
        @user.confirmation_sent_at = Time.current
        @user.resend_confirmation_instructions
        true
      end

      broadcast(sent ? :ok : :invalid)
    end
  end
end
