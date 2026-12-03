# frozen_string_literal: true

module Decidim
  module ContentReview
    module PublishOnAnswer
      private

      def answer_proposal
        super
        PublishReviewedProposal.new(proposal, form.current_user).call if proposal.pending_content_review? && proposal.state_published_at?
      end
    end
  end
end
