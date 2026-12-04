# frozen_string_literal: true

module Decidim
  module ContentReview
    module ParticipantMeetingRegistrations
      def self.prepended(controller)
        controller.after_action :clear_confirmation_notice, only: [:create, :respond]
        controller.around_action :update_withdrawal_notice, only: :destroy
      end

      private

      def update_withdrawal_notice
        withdrawing_interest = meeting.registration_approval_required? && meeting.registrations.find_by(user: current_user)&.approval_interest?
        yield
        return unless withdrawing_interest && flash[:notice] == I18n.t("decidim.meetings.registrations.destroy.success")

        flash[:notice] = I18n.t("decidim.content_review.meeting_registration.interest_withdrawn")
      end

      def clear_confirmation_notice
        return unless meeting.registration_approval_required? && flash[:notice] == I18n.t("decidim.meetings.registrations.create.success")

        flash.delete(:notice)
      end
    end
  end
end
