# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Panamá Conecta access" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en", available_authorizations: ["panama_conecta_handler"]) }
  let(:password) { "dqCFgjfDbC7dPbrv" }
  let(:user) { create(:user, :confirmed, organization:, password:) }
  let(:marker) { "f" * 64 }
  let(:callback) { "/users/auth/panama_conecta/callback" }

  before do
    host! organization.host
    allow(Dbc::PanamaConectaVerification).to receive(:login_only?).and_return(true)
    Decidim::DecidimAwesome::AwesomeConfig.create!(organization:, var: :hashcash_login, value: false)
  end

  around do |example|
    mode = OmniAuth.config.test_mode
    mock = OmniAuth.config.mock_auth[:panama_conecta]
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: marker, info: {})
    example.run
  ensure
    OmniAuth.config.test_mode = mode
    OmniAuth.config.mock_auth[:panama_conecta] = mock
  end

  it "keeps pages public and removes password and registration options" do
    get "/en"
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("login_user_password")
    get "/en/users/sign_in"
    expect(response.body).to include("read everything without an account")
    expect(Nokogiri::HTML(response.body).css(".callout").text).to include("We do not store your name, email or cédula number from Panamá Conecta")
    expect(response.body).not_to include("session_user_password", "/staff/sign_in")
    get "/en/users/sign_up"
    expect(response).to redirect_to("/en/users/sign_in")
    post "/en/users/sign_in", params: { user: { email: user.email, password: } }
    expect(session["warden.user.user.key"]).to be_nil
    expect(response).to redirect_to("/en/users/sign_in")
  end

  it "shows the Spanish privacy prompt and setup" do
    get "/es/users/sign_in"
    expect(response.body).to include("Puedes leer toda la información")
    expect(Nokogiri::HTML(response.body).css(".callout").text).to include("No guardamos tu nombre, correo electrónico ni número de cédula de Panamá Conecta")
    get callback, params: { locale: "es" }
    expect(response.body).to include("Mi nombre inventado", "Evita nombres reales")
  end

  it "blocks participant passkey sign-in" do
    post "/en/passkey_session"
    expect(response).to have_http_status(:not_found)
  end

  it "requires a chosen nickname and an email even if a separate name is submitted" do
    get callback
    token = Nokogiri::HTML(response.body).at_css("[name='user[pending_oauth_token]']")["value"]
    [{ nickname: "", email: "bird@example.org" }, { nickname: "green_bird", email: "" }].each do |fields|
      post "/en/omniauth_registrations", params: { user: fields.merge(name: "Ignored", pending_oauth_token: token, tos_agreement: "1") }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("My made-up name")
      expect(organization.users).to be_empty
    end
  end

  it "returns to the same page before and after confirmation, and on later sign-ins" do
    path = "/en?tab=recent"
    get path
    expect(session["user_return_to"]).to eq(path)
    get "/en/users/sign_in"
    get callback
    expect(response.body).to include("My made-up name")
    token = Nokogiri::HTML(response.body).at_css("[name='user[pending_oauth_token]']")["value"]
    post "/en/omniauth_registrations", params: { user: { pending_oauth_token: token, nickname: "green_bird", name: "Ignored", email: "bird@example.org", tos_agreement: "1" } }
    expect(response).to redirect_to(path)
    participant = organization.users.find_by!(email: "bird@example.org")
    expect(participant.name).to eq(participant.nickname)
    expect(participant).not_to be_confirmed
    reset!
    host! organization.host
    get "/en/users/confirmation", params: { confirmation_token: participant.confirmation_token }
    expect(response).to redirect_to(path)
    expect(participant.reload).to be_confirmed
    reset!
    host! organization.host
    get path
    expect(session["user_return_to"]).to eq(path)
    get callback
    expect(response).to redirect_to(path)
    expect(organization.users.count).to eq(1)
  end

  it "does not share identities or confirmation links across organizations" do
    other = create(:user, confirmed_at: nil)
    expect(other.confirmation_token).to be_present
    create(:identity, user: other, organization: other.organization, provider: "panama_conecta", uid: marker)
    get callback
    expect(response.body).to include("My made-up name")
    get "/en/users/confirmation", params: { confirmation_token: other.confirmation_token }
    expect(other.reload).not_to be_confirmed
    expect(session["warden.user.user.key"]).to be_nil
  end

  it "does not accept an invitation as a participant sign-in" do
    invited = create(:user, organization:)
    invited.invite!
    get "/en/users/invitation/accept", params: { invitation_token: invited.raw_invitation_token }
    expect(response).to have_http_status(:not_found)
  end

  it "does not create another account for a cédula already used for verification" do
    Decidim::Authorization.create!(user:, name: "panama_conecta_handler", unique_id: marker, granted_at: Time.current)
    get callback
    expect(response).to redirect_to("/en/users/sign_in")
    expect(flash[:alert]).to include("already verifies")
  end

  it "restricts the staff form to staff in this organization" do
    create(:user, :admin, :confirmed, email: user.email)
    get "/staff/sign_in"
    expect(response.body).to include("Staff sign-in")
    post "/staff/sign_in", params: { user: { email: user.email, password: } }
    expect(response).to redirect_to("/staff/sign_in")
    expect(session["warden.user.user.key"]).to be_nil
    user.update!(admin: true)
    post "/staff/sign_in", params: { user: { email: user.email, password: } }
    get "/en/account"
    expect(response).to have_http_status(:ok)
  end

  it "only accepts pseudonymous profile fields" do
    sign_in user
    get "/en/account"
    expect(response.body).to include("Do not share confidential")
    expect(response.body).not_to include('name="user[name]"', 'name="user[personal_url]"', 'name="user[avatar]"', "accordion-password")
    put "/en/account", params: { user: { nickname: "new_bird", name: "Ignored", personal_url: "https://example.org", locale: "en", about: "Birds" } }
    expect(user.reload.name).to eq("new_bird")
    expect(user.personal_url).to be_blank
    put "/en/account", params: { user: { nickname: "new_bird", email: "private@example.org", locale: "en" } }
    expect(user.reload.unconfirmed_email).to eq("private@example.org")
  end

  it "reserves a deleted identity without granting access to the deleted account" do
    create(:identity, user:, organization:, provider: "panama_conecta", uid: marker)
    sign_in user
    get "/en/account/delete"
    expect(response.body).to include("cannot register again")
    delete "/en/account"
    expect(user.reload).to be_deleted
    expect(user.identities.count).to eq(1)
    get callback
    expect(response).to redirect_to("/en/users/sign_in")
    expect(flash[:alert]).to include("deleted account")
  end

  it "releases the identity when retention is disabled" do
    allow(Dbc::PanamaConectaVerification).to receive(:retain_identity?).and_return(false)
    Decidim::Authorization.create!(user:, name: "panama_conecta_handler", unique_id: marker, granted_at: Time.current)
    create(:identity, user:, organization:, provider: "panama_conecta", uid: marker)
    sign_in user
    delete "/en/account"
    expect(user.reload.identities).to be_empty
    get callback
    expect(response.body).to include("My made-up name")
  end

  it "does not send participants password resets" do
    post "/en/users/password", params: { user: { email: user.email } }
    expect(user.reload.reset_password_token).to be_nil
    user.update!(admin: true)
    post "/en/users/password", params: { user: { email: user.email } }
    expect(user.reload.reset_password_token).to be_present
  end

  context "when the participant chose a language" do
    let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "es", available_authorizations: ["panama_conecta_handler"]) }
    let(:page_language) { Nokogiri::HTML(response.body).at_css("html")["lang"] }

    # Panamá Conecta returns to the callback without the language.
    def return_from_conecta(locale)
      post "/users/auth/panama_conecta", params: { locale: }
      get callback
    end

    it "keeps it for a new participant and their emails" do
      return_from_conecta("en")
      expect(page_language).to eq("en")
      form = Nokogiri::HTML(response.body).at_css("#omniauth-register-form")
      token = form.at_css("[name='user[pending_oauth_token]']")["value"]
      perform_enqueued_jobs { post form["action"], params: { user: { pending_oauth_token: token, nickname: "green_bird", email: "bird@example.org", tos_agreement: "1" } } }

      expect(response).to redirect_to("/en")
      expect(organization.users.find_by!(email: "bird@example.org").locale).to eq("en")
      expect(ActionMailer::Base.deliveries.map(&:subject)).to eq(["Confirmation instructions"])
    end

    it "keeps and saves it for a returning participant without a saved language" do
      user.update!(locale: nil)
      create(:identity, user:, organization:, provider: "panama_conecta", uid: marker)
      return_from_conecta("en")

      expect(response).to redirect_to("/en")
      expect(user.reload.locale).to eq("en")
    end

    it "uses the saved language of a returning participant" do
      user.update!(locale: "es")
      create(:identity, user:, organization:, provider: "panama_conecta", uid: marker)
      get "/en?tab=recent"
      return_from_conecta("en")

      expect(response).to redirect_to("/es?tab=recent")
      expect(user.reload.locale).to eq("es")
    end

    it "ignores a language the organization does not have" do
      return_from_conecta("fr")

      expect(page_language).to eq("es")
    end
  end

  it "can disable standalone verification independently" do
    allow(Dbc::PanamaConectaVerification).to receive(:standalone?).and_return(false)
    sign_in user
    get "/en/authorizations"
    expect(response.body).not_to include("panama_conecta_handler")
    get "/en/authorizations/new", params: { handler: "panama_conecta_handler" }
    expect(response).to have_http_status(:not_found)
  end
end
