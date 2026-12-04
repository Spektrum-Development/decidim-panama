# frozen_string_literal: true

module Decidim
  module ContentReview
    module MarkApprovedAttendee
      def call
        return super unless registration.meeting.registration_approval_required?

        registration.with_lock do
          return broadcast(:invalid) unless registration.approval_confirmed?

          super
        end
      end

      private

      def meeting
        registration.meeting
      end
    end
  end
end
