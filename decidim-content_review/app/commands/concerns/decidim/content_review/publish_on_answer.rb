# frozen_string_literal: true

module Decidim
  module ContentReview
    module PublishOnAnswer
      def call
        return super unless AnswerTranslations.enabled?

        proposal.with_lock do
          form.review_proposal = proposal
          super
        end
      end

      private

      def answer_proposal
        super
        PublishReviewedProposal.new(proposal, form.current_user).call if proposal.pending_content_review? && proposal.state_published_at?
      end
    end
  end
end
