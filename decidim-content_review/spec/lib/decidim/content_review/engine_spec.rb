# frozen_string_literal: true

require "rails_helper"

RSpec.describe Decidim::ContentReview::Engine do
  it "loads and isolates the local engine" do
    expect(described_class).to be_isolated
    expect(Rails.application.railties).to include(described_class.instance)
  end

  it "registers the engine migrations with Rails" do
    expect(described_class.paths["db/migrate"].existent).to eq([described_class.root.join("db/migrate").to_s])
  end

  it "loads the engine translations in English and Spanish" do
    expect(I18n.t!("decidim.content_review.name", locale: :en)).to eq("Content review")
    expect(I18n.t!("decidim.content_review.name", locale: :es)).to eq("Revisión de contenido")
  end
end
