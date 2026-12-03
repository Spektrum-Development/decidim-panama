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
        Decidim.menu :admin_menu do |menu|
          menu.add_item :content_review,
                        I18n.t("decidim.content_review.name"),
                        decidim_admin_content_review.root_path,
                        icon_name: "user-voice-line",
                        position: 1,
                        active: is_active_link?(decidim_admin_content_review.root_path),
                        if: allowed_to?(:update, :organization, organization: current_organization)
        end
      end
    end
  end
end
