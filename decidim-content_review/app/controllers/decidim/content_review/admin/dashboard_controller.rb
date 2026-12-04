# frozen_string_literal: true

module Decidim
  module ContentReview
    module Admin
      class DashboardController < ApplicationController
        def show
          enforce_permission_to :update, :organization, organization: current_organization

          @pending_proposals = pending_proposals.includes(component: :participatory_space).order(:updated_at, :id).page(params[:page])
        end
      end
    end
  end
end
