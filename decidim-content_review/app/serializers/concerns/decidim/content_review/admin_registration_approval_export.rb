# frozen_string_literal: true

module Decidim
  module ContentReview
    module AdminRegistrationApprovalExport
      def serialize
        data = super
        return data unless resource.meeting.registration_approval_required?

        data.merge(approval_status: resource.approval_status, code: resource.approval_confirmed? ? resource.code : nil)
      end
    end
  end
end
