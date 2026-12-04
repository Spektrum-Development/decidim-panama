# frozen_string_literal: true

module Decidim
  module ContentReview
    module DocumentLogPresenter
      private

      def action_string
        case action
        when "mark_document_reviewed", "clear_document_reviewed", "mark_document_fact_checked", "clear_document_fact_checked"
          "decidim.content_review.admin_log.document.#{action}"
        else
          super
        end
      end
    end
  end
end
