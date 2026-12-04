# frozen_string_literal: true

module Decidim
  module ContentReview
    module ApprovedMeetingCapacity
      private

      def available_slots_greater_than_or_equal_to_registrations_count
        return super unless meeting.registration_approval_required?

        errors.add(:available_slots, :invalid) if available_slots < meeting.confirmed_registrations.count
      end

      def reserved_slots_lower_than_or_equal_to_rest_available_slots_and_registrations_count
        return super unless meeting.registration_approval_required?

        total_slots = available_slots - meeting.confirmed_registrations.count
        errors.add(:reserved_slots, I18n.t("decidim.meetings.admin.registrations.form.reserved_slots_less_than", count: total_slots)) if reserved_slots > total_slots
      end
    end
  end
end
