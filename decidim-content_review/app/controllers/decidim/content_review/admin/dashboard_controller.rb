# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DashboardController < Decidim::Admin::ApplicationController
        layout "decidim/admin/application"

        def show
          enforce_permission_to :update, :organization, organization: current_organization
        end
      end
    end
  end
end
