# frozen_string_literal: true

module Decidim
  module ContentReview
    class PublishReviewedProposal < Decidim::Proposals::PublishProposal
      def call
        @proposal.with_lock do
          next unless @proposal.pending_content_review? && @proposal.state_published_at? && @proposal.proposal_state

          publish_proposal
          raise ActiveRecord::RecordInvalid, @proposal unless @proposal.published?

          increment_scores
          send_notification
          send_notification_to_participatory_space
        end
      end
    end
  end
end
