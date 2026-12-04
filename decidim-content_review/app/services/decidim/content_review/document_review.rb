# frozen_string_literal: true

module Decidim
  module ContentReview
    module DocumentReview
      STATUS_FIELDS = {
        reviewed: :content_review_reviewed,
        fact_checked: :content_review_fact_checked
      }.freeze

      module_function

      def for_organization(organization)
        components = Decidim::Component.for_organization(organization:).where(manifest_name: "proposals").reorder(nil)
        proposals = Decidim::Proposals::Proposal.where(component: components.select(:id))
        participants = proposals.with_participants_origin.where.not(id: proposals.with_any_origin("official", "meeting").reselect(:id))
        Decidim::Attachment.joins(file_attachment: :blob)
                           .where(attached_to_type: Decidim::Proposals::Proposal.polymorphic_name, attached_to_id: participants.reselect(:id))
      end

      def participant_proposal?(proposal)
        return false unless proposal.is_a?(Decidim::Proposals::Proposal)

        authors = proposal.authors
        authors.any?(Decidim::UserBaseEntity) && authors.none?(Decidim::Organization) && authors.none?(Decidim::Meetings::Meeting)
      end

      def update_statuses!(document, reviewer, statuses)
        document.with_lock do
          changes = STATUS_FIELDS.filter_map do |status, attribute|
            value = statuses.fetch(status)
            [attribute, value] if document[attribute] != value
          end.to_h
          return if changes.empty?

          # Write only the review flags and log the decisions in the same transaction.
          # Traceability.update! would also run the attachment's upload callbacks.
          saved = document.update_columns(changes) # rubocop:disable Rails/SkipsModelValidations -- these flags are independent of upload validation
          raise ActiveRecord::RecordNotSaved, "Document review statuses could not be saved" unless saved

          STATUS_FIELDS.each do |status, attribute|
            next unless changes.has_key?(attribute)

            action = changes.fetch(attribute) ? "mark_document_#{status}" : "clear_document_#{status}"
            Decidim::ActionLogger.log(action, reviewer, document, nil)
          end
        end
      end
    end
  end
end
