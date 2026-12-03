# frozen_string_literal: true

module Decidim
  module ContentReview
    module ProposalLogPresenter
      private

      def action_string
        return "decidim.content_review.admin_log.proposal.submit_for_content_review" if action == ProposalReview::SUBMISSION_ACTION

        super
      end
    end
  end
end
