# frozen_string_literal: true

require "rails_helper"

describe "Panama Conecta verification" do
  let(:organization) { create(:organization, available_authorizations: ["panama_conecta_handler"]) }
  let(:verification_marker) { "a" * 64 }
  let(:uid) { verification_marker }
  let(:auth_hash) { OmniAuth::AuthHash.new(provider: "panama_conecta", uid:, info: {}) }

  around do |example|
    original_test_mode = OmniAuth.config.test_mode
    original_mock_auth = OmniAuth.config.mock_auth[:panama_conecta]

    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:panama_conecta] = auth_hash
    example.run
  ensure
    OmniAuth.config.test_mode = original_test_mode
    if original_mock_auth
      OmniAuth.config.mock_auth[:panama_conecta] = original_mock_auth
    else
      OmniAuth.config.mock_auth.delete(:panama_conecta)
    end
  end

  before do
    switch_to_host(organization.host)
    allow(Dbc::PanamaConectaVerification).to receive(:login_enabled?).and_return(false)
  end

  def start_panama_conecta_sign_in
    visit decidim.new_user_session_path
    find('a[href*="panama_conecta"]').click
  end

  def visit_authorizations
    within_user_menu do
      click_on "My account"
    end

    click_on "Authorizations"
  end

  def expect_timestamps_rounded_to_hour(authorization)
    [:created_at, :updated_at, :granted_at].each do |attribute|
      timestamp = authorization.public_send(attribute).utc
      expect(timestamp.min).to eq(0)
      expect(timestamp.sec).to eq(0)
      expect(timestamp.usec).to eq(0)
    end
  end

  it "creates an account and grants the Panama Conecta authorization" do
    allow(Dbc::PanamaConectaVerification).to receive(:login_enabled?).and_return(true)
    start_panama_conecta_sign_in

    expect(find_by_id("registration_user_nickname").value).to match(/\A[a-z]+_[a-z]+[0-9]+\z/)
    fill_in :registration_user_nickname, with: "blue_bird"
    fill_in :registration_user_email, with: "panama.test@example.org"
    check :registration_user_tos_agreement
    check :registration_user_newsletter
    within "#omniauth-register-form" do
      click_on "Complete profile"
    end

    expect(page).to have_no_css("#omniauth-register-form")
    user = organization.users.find_by!(email: "panama.test@example.org")
    expect(user).not_to be_confirmed
    expect(user.name).to eq("blue_bird")
    visit "/en/users/confirmation?confirmation_token=#{user.confirmation_token}"
    expect_user_logged
    user.reload
    identity = user.identities.find_by!(provider: "panama_conecta", uid:)
    authorization = Decidim::Authorization.find_by!(user:, name: "panama_conecta_handler")

    expect(identity).to be_present
    expect(authorization.unique_id).to eq(PanamaConectaHandler.new(user:).unique_id)
    expect(authorization.granted_at).to be_present
    expect_timestamps_rounded_to_hour(authorization)
  end

  it "hides the sign-in option and rejects callbacks without a verification session", driver: :rack_test do
    visit decidim.new_user_session_path
    expect(page).to have_no_link(href: /panama_conecta/)

    visit "/users/auth/panama_conecta/callback"

    expect(page.status_code).to eq(404)
  end

  context "when user exists" do
    let(:user) do
      create(:user, :confirmed, organization:, email: "panama.test@example.org",
                                extended_data: { "panama_conecta_marker" => verification_marker })
    end
    let!(:identity) { create(:identity, user:, organization:, provider: "panama_conecta", uid:) }

    it "grants the authorization when an existing identity signs in again" do
      login_as user, scope: :user
      visit decidim.root_path
      visit_authorizations

      within ".authorizations-list" do
        click_on "Panamá Conecta"
      end

      expect(page).to have_content("Verify with Panamá Conecta")
      click_on "Send"
      expect(page).to have_content("You have been successfully authorized")
      authorization = Decidim::Authorization.find_by!(user:, name: "panama_conecta_handler")
      expect(authorization.granted_at).to be_present
      expect_timestamps_rounded_to_hour(authorization)
    end
  end

  context "when an email-and-password user has no Panama Conecta identity" do
    let(:user) do
      create(:user, :confirmed, organization:, email: "panama.test@example.org")
    end

    it "shows a heading and lets the user continue without JavaScript", driver: :rack_test do
      login_as user, scope: :user
      visit decidim_verifications.authorizations_path

      within ".authorizations-list" do
        click_on "Panamá Conecta"
      end
      click_on "Send"

      expect(page).to have_css("h1", exact_text: "Panamá Conecta")
      click_on "Continue to Panamá Conecta"
      expect(page).to have_content("You have been successfully authorized")
    end

    it "verifies the user without linking a Panama Conecta identity" do
      login_as user, scope: :user
      visit decidim.root_path
      visit_authorizations

      within ".authorizations-list" do
        click_on "Panamá Conecta"
      end

      expect(page).to have_content("Verify with Panamá Conecta")
      click_on "Send"

      expect(page).to have_content("You have been successfully authorized")
      expect(user.reload.extended_data.with_indifferent_access[:panama_conecta_marker]).to eq(verification_marker)

      authorization = Decidim::Authorization.find_by!(user:, name: "panama_conecta_handler")
      expect(authorization.unique_id).to eq(verification_marker)
      expect(authorization.granted_at).to be_present
      expect(user.identities.find_by(provider: "panama_conecta")).to be_nil
      expect_timestamps_rounded_to_hour(authorization)
    end

    it "respects an identity reserved before email confirmation", driver: :rack_test do
      other = create(:user, organization:)
      create(:identity, user: other, organization:, provider: "panama_conecta", uid:)
      login_as user, scope: :user
      visit decidim_verifications.authorizations_path
      within(".authorizations-list") { click_on "Panamá Conecta" }
      click_on "Send"
      click_on "Continue to Panamá Conecta"
      expect(page).to have_content("We could not complete verification")
      expect(user.reload.extended_data).not_to have_key("panama_conecta_marker")
    end

    it "does not keep the marker when the authorization is already used by another user" do
      other_user = create(:user, :confirmed, organization:)
      Decidim::Authorization.create!(
        user: other_user,
        name: "panama_conecta_handler",
        unique_id: verification_marker,
        granted_at: Time.current
      )

      login_as user, scope: :user
      visit decidim.root_path
      visit_authorizations

      within ".authorizations-list" do
        click_on "Panamá Conecta"
      end

      expect(page).to have_content("Verify with Panamá Conecta")
      click_on "Send"

      expect(page).to have_content("This Panamá Conecta identity has already verified another account on this site.")
      expect(page).to have_no_content("There was a problem creating the authorization.")
      expect(page).to have_no_content(other_user.nickname)
      expect(user.reload.extended_data.with_indifferent_access).not_to have_key(:panama_conecta_marker)
      expect(Decidim::Authorization.find_by(user:, name: "panama_conecta_handler")).to be_nil
      expect(Decidim::Verifications::Conflict.find_by(current_user: user, managed_user: other_user)).to be_present
    end

    it "explains in Spanish that the identity already verified another account", driver: :rack_test do
      other_user = create(:user, :confirmed, organization:)
      Decidim::Authorization.create!(user: other_user, name: "panama_conecta_handler", unique_id: verification_marker, granted_at: Time.current)
      user.update!(locale: "es")
      login_as user, scope: :user
      visit decidim_verifications.authorizations_path(locale: "es")
      within(".authorizations-list") { click_on "Panamá Conecta" }
      click_on "Enviar"
      click_on "Continuar a Panamá Conecta"
      expect(page).to have_content("Esta identidad de Panamá Conecta ya verificó otra cuenta en este sitio.")
      expect(Decidim::Authorization.find_by(user:, name: "panama_conecta_handler")).to be_nil
    end
  end
end
