# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Content review admin" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }

  before { host! organization.host }

  it "links from the admin menu to Content Review and switches between its tabs" do
    sign_in create(:user, :admin, :confirmed, organization:)
    get "/en/admin"

    dashboard = Capybara.string(response.body).find_link("Content review")
    get dashboard[:href]

    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_css("h1", exact_text: "Content review")
    expect(page).to have_text("No proposals are pending review.")
    expect(page).to have_css(".tab-x-container .is-active a", exact_text: "Proposals (0)")

    documents_tab = page.find(".tab-x-container").find_link("Documents (0)")
    get documents_tab[:href]

    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_css("h1", exact_text: "Content review")
    expect(page).to have_css(".tab-x-container .is-active a", exact_text: "Documents (0)")
    expect(page).to have_css(".tab-x-container .is-active", count: 1)
    expect(page.find(".tab-x-container")).to have_link("Proposals (0)", href: dashboard[:href])
  end

  it "denies dashboard access to participants" do
    sign_in create(:user, :confirmed, organization:)
    get "/en/admin/content_review"

    expect(response).to have_http_status(:redirect)
  end
end
