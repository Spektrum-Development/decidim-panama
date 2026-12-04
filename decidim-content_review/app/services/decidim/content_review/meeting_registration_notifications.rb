# frozen_string_literal: true

module Decidim
  module ContentReview
    class MeetingRegistrationNotifications
      EVENT_SCOPE = "decidim.events.content_review.meeting_registration"

      def self.deliver_after_commit(registration)
        meeting = registration.meeting
        user = registration.user
        status = registration.approval_status
        code = registration.code if registration.approval_confirmed?

        ActiveRecord.after_all_transactions_commit do
          MeetingRegistrationMailer.status_update(meeting, user, status, code).deliver_later
          Decidim::EventsManager.publish(
            event: "#{EVENT_SCOPE}.#{status}",
            event_class: MeetingRegistrationStatusEvent,
            resource: meeting,
            affected_users: [user],
            extra: { registration_code: code }.compact
          )
        end
      end
    end
  end
end
