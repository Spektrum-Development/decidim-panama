# frozen_string_literal: true

module Decidim
  module ContentReview
    module SkipApprovalWaitlistPromotion
      private

      def promote_users_from_waitlist
        super unless meeting.registration_approval_required?
      end
    end
  end
end
