# frozen_string_literal: true

module Decidim
  module ContentReview
    module MeetingApproval
      def registration_approval_required?
        official? && component.settings.require_registration_approval?
      end

      def confirmed_registrations
        return registrations.registered unless registration_approval_required?

        registrations.approval_confirmed
      end

      def has_available_slots?
        return super unless registration_approval_required?

        available_slots.zero? || remaining_slots.positive?
      end

      def remaining_slots
        return super unless registration_approval_required?

        available_slots - reserved_slots - confirmed_registrations.count
      end

      def public_participants
        return super unless registration_approval_required?

        super.where(decidim_meetings_registrations: { approval_status: "confirmed" })
      end

      def waitlist_enabled?
        !registration_approval_required? && super
      end

      def iframe_access_level_allowed_for_user?(user)
        return super unless registration_approval_required? && iframe_access_level_registered?

        confirmed_registrations.exists?(user:)
      end

      private

      def can_participate_in_meeting?(user)
        return super unless private_meeting? && registration_approval_required?

        user.present? && confirmed_registrations.exists?(user:)
      end
    end
  end
end
