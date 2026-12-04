# frozen_string_literal: true

module Decidim
  module ContentReview
    module ValidateApprovedRegistrationCode
      def registration
        return super unless meeting.registration_approval_required?

        @registration ||= meeting.confirmed_registrations.find_by(code:, validated_at: nil)
      end
    end
  end
end
