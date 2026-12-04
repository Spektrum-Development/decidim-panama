# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class ApplicationController < Decidim::Admin::ApplicationController
        PENDING_DOCUMENT_STATUSES = { content_review_reviewed: false, content_review_fact_checked: false }.freeze

        layout "decidim/admin/application"
        helper Decidim::PaginateHelper
        helper_method :pending_proposal_count, :pending_document_count, :registration_meeting_count

        private

        def pending_proposal_count
          @pending_proposals ? @pending_proposals.total_count : pending_proposals.count
        end

        def pending_document_count
          reviewable_documents.where(PENDING_DOCUMENT_STATUSES).count
        end

        def pending_proposals
          proposals = Decidim::Proposals::Proposal.where(component: review_components, id: ProposalReview.submitted_ids) # rubocop:disable Decidim/OrganizationScopedFinder -- review_components is scoped to the current organization
          proposals.drafts.not_hidden
        end

        def review_components
          Decidim::Component.for_organization(organization: current_organization)
                            .where(manifest_name: "proposals")
                            .select { |component| component.settings.hold_participant_proposals_until_state_assigned? }
        end

        def reviewable_documents
          DocumentReview.for_organization(current_organization)
        end

        def registration_meeting_count
          @registration_meetings ? @registration_meetings.total_count : registration_meetings.count
        end

        def registration_meetings
          components = Decidim::Component.for_organization(organization: current_organization).where(manifest_name: "meetings").reorder(nil)
          Decidim::Meetings::Meeting.not_hidden.not_withdrawn.where( # rubocop:disable Decidim/OrganizationScopedFinder -- components are scoped to the current organization
            component: components.select(:id),
            decidim_author_type: Decidim::Organization.name,
            registrations_enabled: true,
            registration_type: :on_this_platform
          )
        end
      end
    end
  end
end
