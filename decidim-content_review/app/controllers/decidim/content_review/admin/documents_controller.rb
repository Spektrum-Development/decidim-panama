# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DocumentsController < ApplicationController
        helper Decidim::AttachmentsHelper

        def index
          enforce_permission_to :update, :organization, organization: current_organization

          @query = params[:q].to_s.strip
          candidates = uploaded_documents.where(id: organization_document_ids)
          if @query.present?
            pattern = "%#{Decidim::Attachment.sanitize_sql_like(@query)}%"
            candidates = candidates.where("decidim_attachments.title::text ILIKE ? OR active_storage_blobs.filename ILIKE ?", pattern, pattern)
          end

          @documents = candidates.preload(:attached_to, file_attachment: :blob).reorder(id: :desc).page(params[:page])
        end

        def update
          enforce_permission_to :update, :organization, organization: current_organization

          document = uploaded_documents.find(params[:id])
          raise ActiveRecord::RecordNotFound unless document.organization == current_organization

          statuses = params.expect(document: [:reviewed, :fact_checked])
          # Update only review metadata. Attachment saves reprocess file metadata.
          saved = document.update(
            content_review_reviewed: statuses[:reviewed] == "1",
            content_review_fact_checked: statuses[:fact_checked] == "1"
          )
          raise ActiveRecord::RecordNotFound unless saved

          redirect_to documents_path(q: params[:q], page: params[:page]),
                      notice: t("decidim.content_review.admin.documents.saved"), status: :see_other
        end
      end
    end
  end
end
