# frozen_string_literal: true

# Open data publishes no accounts or moderation records: only taxonomies from the core datasets.
module Decidim
  class << self
    alias decidim_original_open_data_manifests open_data_manifests

    def open_data_manifests
      decidim_original_open_data_manifests.select { |manifest| manifest.name == :taxonomies }
    end
  end
end

# In to_prepare because registering any export rebuilds the component's export manifests.
Rails.application.config.to_prepare do
  Decidim.find_component_manifest(:proposals)
         .export_manifests
         .find { |manifest| manifest.name == :proposals }
         .open_data_serializer(Dbc::OpenDataProposalSerializer)
end
