# frozen_string_literal: true

module Decidim
  module ContentReview
    module JoinMeetingForApproval
      private

      def create_registration
        return super unless meeting.registration_approval_required?

        @registration = meeting.registrations.create!(user: current_user, approval_status: :interest, public_participation: false, attendance_score_awarded: false)
      end

      def send_email_confirmation
        return super unless meeting.registration_approval_required?

        MeetingRegistrationNotifications.deliver_after_commit(registration)
      end

      def send_notification_confirmation
        super unless meeting.registration_approval_required?
      end

      def notify_admin_over_percentage
        super unless meeting.registration_approval_required?
      end

      def increment_score
        return if meeting.registration_approval_required?

        current_user.with_lock { super }
        registration.update!(attendance_score_awarded: true)
      end
    end
  end
end
