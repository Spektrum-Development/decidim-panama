# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Refused page after sign-in" do
  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en", available_authorizations: ["panama_conecta_handler"]) }
  let(:password) { "dqCFgjfDbC7dPbrv" }
  let(:user) { create(:user, :confirmed, organization:, password:) }
  let(:permissions) { { "create" => { "authorization_handlers" => { "panama_conecta_handler" => { "options" => {} } } } } }
  let(:component) { create(:proposal_component, :with_creation_enabled, organization:, permissions:) }
  let(:new_proposal_path) { Decidim::EngineRouter.main_proxy(component).new_proposal_path }
  let(:origin) { "http://#{organization.host}" }
  let(:sign_in_url) { "#{origin}/en/users/sign_in" }

  before do
    host! organization.host
    Decidim::DecidimAwesome::AwesomeConfig.create!(organization:, var: :hashcash_login, value: false)
  end

  def sign_in
    post "/en/users/sign_in", params: { user: { email: user.email, password: } }, headers: { "Referer" => sign_in_url }
  end

  it "lands on a page with the unauthorized message instead of looping" do
    get new_proposal_path
    expect(response).to redirect_to(sign_in_url)

    sign_in
    expect(response).to redirect_to("#{origin}#{new_proposal_path}")

    get new_proposal_path, headers: { "Referer" => sign_in_url }
    expect(response).to redirect_to("/en")

    follow_redirect!
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("You are not authorized to perform this action")
  end

  context "when the user is already signed in" do
    before { sign_in }

    it "does not go back to the second factor page in another locale" do
      get new_proposal_path, headers: { "Referer" => "#{origin}/es/two_factor_challenge" }

      expect(response).to redirect_to("/en")
    end

    it "does not go back to the sign-in page written with a trailing slash" do
      get new_proposal_path, headers: { "Referer" => "#{sign_in_url}/" }

      expect(response).to redirect_to("/en")
    end

    it "does not go back to another site" do
      get new_proposal_path, headers: { "Referer" => "http://other.example.org/en/processes" }

      expect(response).to redirect_to("/en")
    end

    it "still goes back to an ordinary page of the site" do
      get new_proposal_path, headers: { "Referer" => "#{origin}/en/processes" }

      expect(response).to redirect_to("#{origin}/en/processes")
    end

    context "with a refused page of the admin panel" do
      let(:user) { create(:user, :user_manager, :confirmed, :admin_terms_accepted, organization:, password:) }

      it "goes to the admin dashboard" do
        get "/en/admin/newsletters", headers: { "Referer" => sign_in_url }

        expect(response).to redirect_to("/en/admin/")
      end
    end
  end
end
