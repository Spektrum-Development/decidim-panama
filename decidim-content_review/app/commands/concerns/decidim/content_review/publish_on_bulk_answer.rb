# frozen_string_literal: true

module Decidim
  module ContentReview
    module PublishOnBulkAnswer
      def call
        return super unless AnswerTranslations.enabled?

        return broadcast(:invalid, :missing_translations) if proposals.any? do |proposal|
          AnswerTranslations.missing_locales(proposal.answer, component.organization).present?
        end

        super
      end

      private

      def proposals
        published = super
        held = published.unscope(where: :published_at).drafts.where(id: ProposalReview.submitted_ids)
                        .where.not(proposal_state: nil)
        @review_proposals ||= published.or(held) # rubocop:disable Decidim/OrganizationScopedFinder -- both branches retain the native component scope
      end

      def mark_proposal_as_answered(proposal)
        super
        PublishReviewedProposal.new(proposal, user).call if proposal.pending_content_review?
      end
    end
  end
end
