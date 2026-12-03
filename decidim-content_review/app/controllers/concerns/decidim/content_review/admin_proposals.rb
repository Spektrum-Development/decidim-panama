# frozen_string_literal: true

module Decidim
  module ContentReview
    module AdminProposals
      private

      def collection
        published = super
        held = published.unscope(where: :published_at).drafts.where(id: ProposalReview.submitted_ids)
        published.or(held) # rubocop:disable Decidim/OrganizationScopedFinder -- both branches retain the native component scope
      end
    end
  end
end
