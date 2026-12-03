# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DashboardController < Decidim::Admin::ApplicationController
        layout "decidim/admin/application"
        helper Decidim::PaginateHelper

        def show
          enforce_permission_to :update, :organization, organization: current_organization

          proposals = Decidim::Proposals::Proposal.where(component: review_components, id: ProposalReview.submitted_ids) # rubocop:disable Decidim/OrganizationScopedFinder -- review_components is scoped to the current organization
          @pending_proposals = proposals.drafts.not_hidden.includes(component: :participatory_space).order(:updated_at, :id).page(params[:page])
        end

        private

        def review_components
          Decidim::Component.for_organization(organization: current_organization)
                            .where(manifest_name: "proposals")
                            .select { |component| component.settings.hold_participant_proposals_until_state_assigned? }
        end
      end
    end
  end
end
