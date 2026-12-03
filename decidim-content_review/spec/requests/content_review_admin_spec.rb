# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Content review admin" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }

  before { host! organization.host }

  it "links from the admin menu to the content review dashboard" do
    sign_in create(:user, :admin, :confirmed, organization:)
    get "/en/admin"

    dashboard = Capybara.string(response.body).find_link("Content review")
    get dashboard[:href]

    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_css("h1", exact_text: "Content review")
  end

  it "denies dashboard access to participants" do
    sign_in create(:user, :confirmed, organization:)
    get "/en/admin/content_review"

    expect(response).to have_http_status(:redirect)
  end
end
