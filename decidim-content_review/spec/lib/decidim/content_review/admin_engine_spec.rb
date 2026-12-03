# frozen_string_literal: true

require "rails_helper"

RSpec.describe Decidim::ContentReview::AdminEngine do
  it "loads and isolates the admin engine" do
    expect(described_class).to be_isolated
    expect(Rails.application.railties).to include(described_class.instance)
  end

  it "mounts below the localized Decidim admin path" do
    routes = Decidim::Core::Engine.routes.url_helpers
    expect(routes.decidim_admin_content_review_path(locale: :es)).to eq("/es/admin/content_review")
  end
end
