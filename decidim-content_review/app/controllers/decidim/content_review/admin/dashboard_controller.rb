# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DashboardController < ApplicationController
        before_action :prepare_queue

        def show
          enforce_permission_to :update, :organization, organization: current_organization

          @pending_proposals = @kinds.filter(pending_proposals, params[:kind]).preload(:taxonomies, :attachments, :proposal_state, component: :participatory_space)
                                     .reorder(:created_at, :id).page(params[:page])
        end

        def publish
          enforce_permission_to :update, :organization, organization: current_organization

          ids = Array(params.permit(proposal_ids: [])[:proposal_ids]).uniq
          if @review.publish(pending_proposals, ids)
            flash[:notice] = t("decidim.content_review.admin.dashboard.published", count: ids.size)
          else
            flash[:alert] = t("decidim.content_review.admin.dashboard.invalid")
          end
          redirect_to root_path(kind: params[:kind])
        end

        def flag_claim
          enforce_permission_to :update, :organization, organization: current_organization

          proposal = pending_proposals.find(params[:id])
          proposal.with_lock do
            if proposal.pending_content_review? && @kinds.claim && @kinds.quick?(proposal)
              Decidim.traceability.perform_action!("update", proposal, current_user) do
                proposal.update!(taxonomies: proposal.taxonomies + [@kinds.claim])
              end
              flash[:notice] = t("decidim.content_review.admin.dashboard.flagged")
            else
              flash[:alert] = t("decidim.content_review.admin.dashboard.invalid")
            end
          end
          redirect_to root_path(kind: params[:kind])
        end

        private

        def prepare_queue
          @kinds = SubmissionKinds.new(current_organization)
          @review = OpinionReview.new(current_user, @kinds)
        end
      end
    end
  end
end
