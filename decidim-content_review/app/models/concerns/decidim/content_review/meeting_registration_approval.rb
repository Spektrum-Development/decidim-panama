# frozen_string_literal: true

module Decidim
  module ContentReview
    module MeetingRegistrationApproval
      extend ActiveSupport::Concern

      prepended do
        enum :approval_status, { interest: "interest", confirmed: "confirmed", declined: "declined" },
             prefix: :approval, validate: true
      end

      def registered?
        return super unless meeting&.registration_approval_required?

        approval_confirmed?
      end

      def waiting_list?
        return super unless meeting&.registration_approval_required?

        false
      end

      def validated?
        return false if meeting&.registration_approval_required? && !approval_confirmed?

        super
      end
    end
  end
end
