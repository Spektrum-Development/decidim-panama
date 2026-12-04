# frozen_string_literal: true

module Decidim
  module ContentReview
    module DocumentPanelPartials
      DOCUMENT_PARTIALS = %w(decidim/application/documents decidim/application/component_documents).freeze

      private

      def render_to_string(options, &)
        # Cells render partials through Tilt, which bypasses Deface.
        return controller.view_context.extend(Decidim::AttachmentsHelper).render(options.slice(:partial, :formats, :locals), &) if DOCUMENT_PARTIALS.include?(options[:partial])

        super
      end
    end
  end
end
