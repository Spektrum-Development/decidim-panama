# frozen_string_literal: true

module Decidim
  module ContentReview
    class Engine < ::Rails::Engine
      isolate_namespace Decidim::ContentReview

      initializer "decidim_content_review.proposal_settings" do
        Decidim.component_registry.find(:proposals).settings(:global) do |settings|
          settings.attribute :hold_participant_proposals_until_state_assigned, type: :boolean, default: false
        end
      end
    end
  end
end
