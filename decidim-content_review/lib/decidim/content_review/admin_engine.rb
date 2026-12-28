# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin; end

    class AdminEngine < ::Rails::Engine
      isolate_namespace Decidim::ContentReview::Admin

      paths["db/migrate"] = nil
      paths["lib/tasks"] = nil

      routes do
        root to: "dashboard#show"
        post "publish", to: "dashboard#publish"
        post "proposals/:id/flag_claim", to: "dashboard#flag_claim", as: :flag_claim
        resources :documents, only: [:index, :update]
        resources :meetings, only: :index
      end

      initializer "decidim_content_review_admin.mount_routes" do
        Decidim::Core::Engine.routes do
          extend Decidim::Routes::LocaleRedirects

          scope "/:locale", **locale_scope_options do
            mount Decidim::ContentReview::AdminEngine, at: "/admin/content_review", as: :decidim_admin_content_review
          end
        end
      end

      initializer "decidim_content_review_admin.menu" do
        Decidim.menu :admin_content_review_tabs do |menu|
          menu.add_item :proposals,
                        I18n.t("decidim.content_review.admin.tabs.proposals", count: pending_proposal_count),
                        decidim_admin_content_review.root_path,
                        active: is_active_link?(decidim_admin_content_review.root_path, :exclusive)
          menu.add_item :documents,
                        I18n.t("decidim.content_review.admin.tabs.documents", count: pending_document_count),
                        decidim_admin_content_review.documents_path,
                        active: is_active_link?(decidim_admin_content_review.documents_path, :exclusive)
          menu.add_item :meetings,
                        I18n.t("decidim.content_review.admin.tabs.meetings", count: registration_meeting_count),
                        decidim_admin_content_review.meetings_path,
                        active: is_active_link?(decidim_admin_content_review.meetings_path, :exclusive)
        end

        Decidim.menu :admin_menu do |menu|
          menu.add_item :content_review,
                        I18n.t("decidim.content_review.name"),
                        decidim_admin_content_review.root_path,
                        icon_name: "user-voice-line",
                        position: 1,
                        active: is_active_link?(decidim_admin_content_review.root_path, :inclusive),
                        if: allowed_to?(:update, :organization, organization: current_organization)
        end
      end
    end
  end
end
