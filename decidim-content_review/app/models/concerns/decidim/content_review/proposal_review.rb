# frozen_string_literal: true

module Decidim
  module ContentReview
    module ProposalReview
      extend ActiveSupport::Concern

      SUBMISSION_ACTION = "submit_for_content_review"

      def self.submitted_ids
        Decidim::ActionLog.where(action: SUBMISSION_ACTION, resource_type: Decidim::Proposals::Proposal.polymorphic_name)
                          .select(:resource_id)
      end

      def pending_content_review?
        draft? && ProposalReview.submitted_ids.exists?(resource_id: id)
      end

      # A document can be reviewed while its proposal is still an unsubmitted draft, which the author has to be able to finish.
      def content_review_locked?
        return true if ProposalReview.submitted_ids.exists?(resource_id: id)

        !draft? && (answered? || attachments.exists?(content_review_reviewed: true))
      end

      def editable_by?(user)
        super && !content_review_locked?
      end
    end
  end
end
