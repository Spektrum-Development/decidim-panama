# frozen_string_literal: true

module Decidim
  module ContentReview
    module ParticipantProposals
      extend ActiveSupport::Concern

      prepended do
        before_action :refuse_locked_proposal, only: [:edit, :update, :edit_draft, :update_draft] # rubocop:disable Rails/LexicallyScopedActionFilter -- defined in the core controller
      end

      def publish
        return super unless HoldProposalPublication.review_required?(@proposal)

        enforce_permission_to :edit, :proposal, proposal: @proposal
        Decidim::Proposals::PublishProposal.call(@proposal, current_user) do
          on(:ok) { |proposal| redirect_to review_proposal_path(proposal) }
          on(:invalid) { redirect_to preview_proposal_path(@proposal), alert: t("decidim.proposals.publish.error") }
        end
      end

      def review
        authenticate_user!
        enforce_permission_to :read, :component

        submitted = Decidim::Proposals::Proposal.from_all_author_identities(current_user)
                                                .not_hidden.where(component: current_component, id: ProposalReview.submitted_ids)
                                                .find(params[:id])
        return redirect_to proposal_path(submitted) if submitted.published?

        render "decidim/content_review/submissions/show"
      end

      private

      def proposal
        return super unless action_name.in?(%w(edit update))

        super || (@proposal = Decidim::Proposals::Proposal.not_hidden.where(component: current_component, id: ProposalReview.submitted_ids).find_by(id: params[:id]))
      end

      def refuse_locked_proposal
        return unless @proposal&.created_by?(current_user) && @proposal.content_review_locked?

        path = @proposal.draft? ? review_proposal_path(@proposal) : proposal_path(@proposal)
        redirect_to path, alert: t("decidim.content_review.submissions.locked")
      end

      def proposal_draft
        Decidim::Proposals::Proposal.from_all_author_identities(current_user)
                                    .not_hidden.only_amendables.drafts
                                    .where(component: current_component).where.not(id: ProposalReview.submitted_ids).first
      end
    end
  end
end
