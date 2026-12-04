# frozen_string_literal: true

module Decidim
  module ContentReview
    module LeaveMeetingWithApproval
      private

      def decrement_score
        super unless @meeting.registration_approval_required? && !registration.approval_confirmed?
      end

      def promote_from_waitlist!
        super unless @meeting.registration_approval_required?
      end
    end
  end
end
