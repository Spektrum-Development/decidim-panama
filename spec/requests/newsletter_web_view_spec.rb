# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Newsletter web view" do
  let(:organization) { create(:organization, default_locale: "en", name: { en: "Test Organization" }) }
  let(:newsletter) { create(:newsletter, :sent, organization:, subject: { en: "Test newsletter" }, body: { en: "Newsletter body content" }) }
  let(:document) { Nokogiri::HTML(response.body) }

  before do
    host! organization.host
    get decidim.newsletter_path(newsletter)
  end

  it "renders the newsletter with the site branding" do
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Newsletter body content")
    expect(document.css("style").text).to match(/\.decidim-bar \{\s*background-color: #0E2A2C;/)
    expect(document.at_css("td.decidim-bar").css("center")).to be_empty
    expect(document.at_css("td.decidim-bar th[align='left'] > a").text.strip).to eq("Test Organization")
  end
end
