# frozen_string_literal: true

module Decidim
  module ContentReview
    module WithdrawMeetingInterestButton
      def show
        return if approval_registration&.approval_declined?
        return super unless pending_interest?

        render if model.registrations_enabled?
      end

      private

      def cancel_button_text
        return super unless pending_interest?

        I18n.t("decidim.content_review.meeting_registration.withdraw_interest")
      end

      def i18n_modal_title
        return super unless pending_interest?

        cancel_button_text
      end

      def i18n_modal_confirmation_text
        return super unless pending_interest?

        I18n.t("decidim.content_review.meeting_registration.withdraw_confirmation")
      end

      def pending_interest?
        approval_registration&.approval_interest?
      end

      def approval_registration
        return unless model.registration_approval_required? && current_user

        return @approval_registration if defined?(@approval_registration)

        @approval_registration = model.registrations.find_by(user: current_user)
      end
    end
  end
end
