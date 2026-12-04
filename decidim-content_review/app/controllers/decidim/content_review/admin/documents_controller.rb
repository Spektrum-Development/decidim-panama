# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DocumentsController < ApplicationController
        DEFAULT_STATUS_FILTER = "hide_reviewed_and_fact_checked"

        STATUS_FILTERS = {
          "show_all" => {},
          "hide_reviewed" => { content_review_reviewed: false },
          "hide_fact_checked" => { content_review_fact_checked: false },
          "hide_reviewed_or_fact_checked" => PENDING_DOCUMENT_STATUSES,
          DEFAULT_STATUS_FILTER => { content_review_reviewed: true, content_review_fact_checked: true }
        }.freeze

        helper Decidim::AttachmentsHelper
        helper_method :document_list_params, :status_filter_options

        def index
          enforce_permission_to :update, :organization, organization: current_organization

          @query = params[:q].to_s.strip
          @status_filter = params[:status_filter].presence_in(STATUS_FILTERS.keys) || DEFAULT_STATUS_FILTER
          candidates = filtered_documents

          if @query.present?
            pattern = "%#{Decidim::Attachment.sanitize_sql_like(@query)}%"
            candidates = candidates.where("decidim_attachments.title::text ILIKE ? OR active_storage_blobs.filename ILIKE ?", pattern, pattern)
          end

          @documents = candidates.preload(:attached_to, file_attachment: :blob).reorder(id: :desc).page(params[:page])
        end

        def update
          enforce_permission_to :update, :organization, organization: current_organization

          document = reviewable_documents.find(params[:id])
          statuses = params.expect(document: [:reviewed, :fact_checked])
          DocumentReview.update_statuses!(
            document,
            current_user,
            reviewed: statuses[:reviewed] == "1",
            fact_checked: statuses[:fact_checked] == "1"
          )

          redirect_to documents_path(document_list_params),
                      notice: t("decidim.content_review.admin.documents.saved"), status: :see_other
        rescue ActiveRecord::RecordNotSaved, ActiveRecord::RecordInvalid
          redirect_to documents_path(document_list_params),
                      alert: t("decidim.content_review.admin.documents.save_failed"), status: :see_other
        end

        private

        def filtered_documents
          conditions = STATUS_FILTERS.fetch(@status_filter)
          return reviewable_documents.where.not(conditions) if @status_filter == DEFAULT_STATUS_FILTER

          reviewable_documents.where(conditions)
        end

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
