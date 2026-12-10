# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Open data" do
  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }

  before { host! organization.host }

  it "lists the datasets without the participant accounts or the moderation records" do
    get "/en/open-data"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("/open-data/download/taxonomies", "/open-data/download/proposals", "/open-data/download/proposal_comments")
    expect(response.body).not_to include("/open-data/download/users", "/open-data/download/moderated_users", "/open-data/download/moderations")
  end

  it "downloads the generated export as a file" do
    Decidim::OpenDataJob.perform_now(organization)

    get "/en/open-data/download"

    expect(response).to have_http_status(:ok)
    expect(response.headers["Content-Disposition"]).to include("#{organization.host}-open-data.zip")
  end
end
