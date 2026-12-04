# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class MeetingsController < ApplicationController
        helper_method :manage_registrations_path

        def index
          enforce_permission_to :update, :organization, organization: current_organization

          @registration_meetings = registration_meetings.includes(component: :participatory_space).order(start_time: :desc, id: :desc).page(params[:page])
          meeting_ids = @registration_meetings.select(&:registration_approval_required?).map(&:id)
          @pending_counts = Decidim::Meetings::Registration.approval_interest.where(meeting: meeting_ids).group(:decidim_meeting_id).count # rubocop:disable Decidim/OrganizationScopedFinder -- meeting_ids come from the organization-scoped page
        end

        private

        def manage_registrations_path(meeting)
          admin = Decidim::EngineRouter.admin_proxy(meeting.component)
          return admin.meeting_registration_approvals_path(meeting) if meeting.registration_approval_required?
          return admin.meeting_registrations_attendees_path(meeting) if meeting.component.settings.registration_code_enabled?

          admin.edit_meeting_registrations_path(meeting)
        end
      end
    end
  end
end
