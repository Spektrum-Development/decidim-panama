# frozen_string_literal: true

module Decidim
  module ContentReview
    module ImagePanelPartials
      private

      def render_to_string(options, &)
        return super unless options[:view] == "show" && DocumentReview.participant_proposal?(resource)

        controller.view_context.extend(Decidim::AttachmentsHelper).render(
          partial: "decidim/content_review/documents/reviewable_photos",
          locals: { photos: }
        )
      end
    end
  end
end
