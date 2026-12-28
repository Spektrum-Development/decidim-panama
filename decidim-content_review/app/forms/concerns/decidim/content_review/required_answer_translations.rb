# frozen_string_literal: true

module Decidim
  module ContentReview
    module RequiredAnswerTranslations
      extend ActiveSupport::Concern

      attr_accessor :review_proposal

      prepended do
        validate :validate_answer_translations
      end

      private

      def validate_answer_translations
        return unless AnswerTranslations.enabled?
        return if state == "not_answered"
        return unless publish_answer? || review_proposal&.state_published_at?

        AnswerTranslations.missing_locales(answer, current_organization).each do |locale|
          errors.add("answer_#{locale}", I18n.t("decidim.content_review.missing_answer", locale_name: locale))
        end
      end
    end
  end
end
