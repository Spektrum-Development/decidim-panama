# frozen_string_literal: true

module Decidim
  module ContentReview
    module LeaveMeetingWithApproval
      def call
        @meeting.with_lock { super }
      end

      private

      def decrement_score
        credited = registration.attendance_score_awarded
        # Older records do not identify which registration earned a point.
        credited = !@meeting.registration_approval_required? && registration.approval_interest? if credited.nil?
        @user.with_lock { super } if credited
      end

      def promote_from_waitlist!
        super unless @meeting.registration_approval_required?
      end
    end
  end
end
