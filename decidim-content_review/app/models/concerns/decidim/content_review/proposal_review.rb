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

      def editable_by?(user)
        !pending_content_review? && super
      end
    end
  end
end
