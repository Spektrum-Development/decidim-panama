# frozen_string_literal: true

module Decidim
  module ContentReview
    module PublishOnAnswer
      def call
        return super unless AnswerTranslations.enabled?

        return super if form.state == "not_answered" || !(form.publish_answer? || proposal.state_published_at?)

        missing = AnswerTranslations.missing_locales(form.answer, proposal.organization)
        return super if missing.empty?

        missing.each do |locale|
          form.errors.add("answer_#{locale}", I18n.t("decidim.content_review.missing_answer", locale_name: locale))
        end
        broadcast(:invalid)
      end

      private

      def answer_proposal
        super
        PublishReviewedProposal.new(proposal, form.current_user).call if proposal.pending_content_review? && proposal.state_published_at?
      end
    end
  end
end
