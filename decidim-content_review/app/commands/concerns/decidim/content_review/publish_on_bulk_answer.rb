# frozen_string_literal: true

module Decidim
  module ContentReview
    module PublishOnBulkAnswer
      def call
        return super unless AnswerTranslations.enabled?

        transaction do
          # Lock in a consistent order and publish the same rows we validated.
          @locked_proposals = proposals.reorder(:id).lock.load
          next broadcast(:invalid, :missing_translations) if @locked_proposals.any? { |proposal| incomplete_answer?(proposal) }

          super
        end
      end

      private

      def incomplete_answer?(proposal)
        AnswerTranslations.missing_locales(proposal.answer, component.organization).present?
      end

      def proposals
        return @locked_proposals if @locked_proposals

        published = super
        held = published.unscope(where: :published_at).drafts.where(id: ProposalReview.submitted_ids)
                        .where.not(proposal_state: nil)
        published.or(held) # rubocop:disable Decidim/OrganizationScopedFinder -- both branches retain the native component scope
      end

      def mark_proposal_as_answered(proposal)
        super
        PublishReviewedProposal.new(proposal, user).call if proposal.pending_content_review?
      end
    end
  end
end
