# frozen_string_literal: true

module Decidim
  module ContentReview
    module ApprovedMeetingAttendeeCount
      def map_model(meeting)
        super
        return unless meeting.registration_approval_required? && meeting.attendees_count.nil?

        self.attendees_count = meeting.confirmed_registrations.where.not(validated_at: nil).count
      end
    end
  end
end
