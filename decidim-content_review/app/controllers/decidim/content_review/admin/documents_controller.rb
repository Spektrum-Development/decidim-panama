# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DocumentsController < ApplicationController
        STATUS_FILTERS = {
          "show_all" => {},
          "hide_reviewed" => { content_review_reviewed: false },
          "hide_fact_checked" => { content_review_fact_checked: false },
          "hide_reviewed_and_fact_checked" => PENDING_DOCUMENT_STATUSES
        }.freeze

        helper Decidim::AttachmentsHelper
        helper_method :document_list_params, :status_filter_options

        def index
          enforce_permission_to :update, :organization, organization: current_organization

          @query = params[:q].to_s.strip
          @status_filter = params[:status_filter].presence_in(STATUS_FILTERS.keys) || "hide_reviewed_and_fact_checked"
          candidates = uploaded_documents.where(id: organization_document_ids)
          candidates = candidates.where(STATUS_FILTERS.fetch(@status_filter))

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

          redirect_to documents_path(document_list_params),
                      notice: t("decidim.content_review.admin.documents.saved"), status: :see_other
        end

        private

        def status_filter_options
          STATUS_FILTERS.keys.map { |filter| [t("decidim.content_review.admin.documents.#{filter}"), filter] }
        end

        def document_list_params
          params.permit(:q, :status_filter, :page).to_h
        end
      end
    end
  end
end
