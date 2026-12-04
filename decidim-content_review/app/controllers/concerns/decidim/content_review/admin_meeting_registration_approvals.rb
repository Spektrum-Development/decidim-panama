# frozen_string_literal: true

module Decidim
  module ContentReview
    module AdminMeetingRegistrationApprovals
      def approvals
        enforce_permission_to(:update, :meeting, meeting:)
        ensure_approval_enabled!

        @status_filter = params[:status_filter].presence_in(approval_statuses)
        @status_totals = meeting.registrations.group(:approval_status).count
        registrations = meeting.registrations.includes(:user).order(id: :desc)
        registrations = registrations.where(approval_status: @status_filter) if @status_filter
        @registrations = registrations.page(params[:page])

        render "decidim/content_review/admin/meeting_registrations/approvals", locals: { meeting:, approval_statuses: }
      end

      def update_approvals
        enforce_permission_to(:update, :meeting, meeting:)
        ensure_approval_enabled!

        inputs = params.permit(:confirm_id, :decision, :status_filter, registration_ids: [])
        ids, decision = inputs[:confirm_id] ? [[inputs[:confirm_id]], "confirmed"] : [inputs.fetch(:registration_ids, []), inputs[:decision]]
        ReviewMeetingRegistrations.call(meeting, ids, decision) do
          on(:ok) { flash[:notice] = approval_message(:saved) }
          on(:no_changes) { flash[:notice] = approval_message(:no_changes) }
          on(:invalid) { flash[:alert] = approval_message(:invalid) }
          on(:capacity_exceeded) { flash[:alert] = approval_message(:capacity_exceeded) }
        end

        redirect_to meeting_registration_approvals_path(meeting, status_filter: inputs[:status_filter].presence_in(approval_statuses)), status: :see_other
      end

      private

      def approval_statuses
        Decidim::Meetings::Registration.approval_statuses.keys
      end

      def ensure_approval_enabled!
        return if meeting.registrations_enabled? && meeting.registration_approval_required?

        raise ActionController::RoutingError, "Not Found"
      end

      def approval_message(key)
        I18n.t(key, scope: "decidim.content_review.admin.meeting_registrations")
      end
    end
  end
end
