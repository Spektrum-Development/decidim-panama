# frozen_string_literal: true

module Decidim
  module ContentReview
    module WithdrawMeetingInterestButton
      def show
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
        return false unless model.registration_approval_required? && current_user

        model.registrations.approval_interest.exists?(user: current_user)
      end
    end
  end
end
