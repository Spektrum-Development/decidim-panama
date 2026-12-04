# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class ApplicationController < Decidim::Admin::ApplicationController
        layout "decidim/admin/application"
        helper Decidim::PaginateHelper
        helper_method :pending_proposal_count, :uploaded_document_count

        private

        def pending_proposal_count
          @pending_proposals ? @pending_proposals.total_count : pending_proposals.count
        end

        def uploaded_document_count
          organization_document_ids.size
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

        def organization_document_ids
          # Attachment owners are polymorphic and resolve their organization through
          # their participatory space, component, or another resource.
          @organization_document_ids ||= uploaded_documents.reorder(nil).preload(:attached_to).find_each.filter_map do |document|
            document.id if document.organization == current_organization
          end
        end

        def uploaded_documents
          Decidim::Attachment.joins(file_attachment: :blob) # rubocop:disable Decidim/OrganizationScopedFinder
                             .where.not("active_storage_blobs.content_type LIKE 'image/%'")
        end
      end
    end
  end
end
