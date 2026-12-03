# frozen_string_literal: true

module Decidim
  module ContentReview
    module HoldProposalPublication
      def self.review_required?(proposal)
        proposal.draft? && proposal.component.settings.hold_participant_proposals_until_state_assigned?
      end

      def call
        return super unless HoldProposalPublication.review_required?(@proposal) || @proposal.pending_content_review?
        return broadcast(:invalid) unless @proposal.authored_by?(@current_user)

        submitted = @proposal.with_lock do
          next false unless @proposal.draft?

          Decidim::ActionLogger.log(ProposalReview::SUBMISSION_ACTION, @current_user, @proposal, nil) unless @proposal.pending_content_review?
          true
        end

        submitted ? broadcast(:ok, @proposal) : broadcast(:invalid)
      end
    end
  end
end
