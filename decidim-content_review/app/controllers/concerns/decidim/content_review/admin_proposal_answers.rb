# frozen_string_literal: true

module Decidim
  module ContentReview
    module AdminProposalAnswers
      private

      def answer_form(proposal)
        super.tap { |form| form.review_proposal = proposal }
      end
    end
  end
end
