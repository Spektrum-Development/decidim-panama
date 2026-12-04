# frozen_string_literal: true

module Decidim
  module ContentReview
    module AdminMeetingAttendeeCheckIn
      def self.prepended(controller)
        controller.before_action :prepare_attendee_check_in, only: :mark_as_attendee
      end

      private

      def prepare_attendee_check_in
        @validation_form = Decidim::Meetings::Admin::ValidateRegistrationCodeForm.new
        return unless meeting.registration_approval_required?
        return if registrations.find(params[:id]).approval_confirmed?

        redirect_to meeting_registrations_attendees_path(meeting),
                    alert: I18n.t("decidim.content_review.admin.meeting_registrations.check_in_requires_confirmation"),
                    status: :see_other
      end
    end
  end
end
