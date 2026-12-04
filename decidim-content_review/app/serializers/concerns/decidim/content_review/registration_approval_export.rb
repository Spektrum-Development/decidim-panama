# frozen_string_literal: true

module Decidim
  module ContentReview
    module RegistrationApprovalExport
      def serialize
        data = super
        return data unless resource.meeting.registration_approval_required?

        data[:approval_status] = resource.approval_status
        data.delete(:code) unless resource.approval_confirmed?
        data
      end
    end
  end
end
