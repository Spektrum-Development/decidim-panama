# frozen_string_literal: true

require "rails_helper"

RSpec.describe "System sign-in" do
  let(:organization) { create(:organization) }
  let(:disable_system_sign_in) { nil }

  before do
    host! organization.host
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("DISABLE_SYSTEM_SIGN_IN").and_return(disable_system_sign_in)
  end

  it "shows the sign-in page by default" do
    get "/system/admins/sign_in"

    expect(response).to have_http_status(:ok)
  end

  context "when disabled" do
    let(:disable_system_sign_in) { "true" }

    it "hides the sign-in page" do
      get "/system/admins/sign_in"

      expect(response).to have_http_status(:not_found)
    end

    it "rejects sign-in submissions" do
      post "/system/admins/sign_in", params: { admin: { email: "admin@example.org", password: "example-password" } }

      expect(response).to have_http_status(:not_found)
    end

    it "keeps participant sign-in available" do
      get "/en/users/sign_in"

      expect(response).to have_http_status(:ok)
    end
  end
end
