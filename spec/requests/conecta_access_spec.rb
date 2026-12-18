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
    expect(response).to redirect_to("/en/users/confirmation/new")
    participant = organization.users.find_by!(email: "bird@example.org")
    expect(participant.name).to eq(participant.nickname)
    expect(participant).not_to be_confirmed
    get callback
    expect(response).to redirect_to("/en/users/confirmation/new")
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

  context "when the participant has not confirmed their email" do
    let(:participant) { organization.users.find_by!(email: "bird@example.org") }
    let(:check_page) { "/en/users/confirmation/new" }
    let(:emails) { ActionMailer::Base.deliveries }
    let(:new_address) { { form_token: "1", user: { email: "robin@example.org" } } }
    let(:form_token) { session["conecta_unconfirmed"]["form_token"] }

    before do
      get callback
      token = Nokogiri::HTML(response.body).at_css("[name='user[pending_oauth_token]']")["value"]
      perform_enqueued_jobs { post "/en/omniauth_registrations", params: { user: { pending_oauth_token: token, nickname: "green_bird", email: "bird@example.org", tos_agreement: "1" } } }
    end

    it "shows where the email went on the first sign-in and on later ones" do
      expect(response).to redirect_to(check_page)
      follow_redirect!
      expect(response.body).to include("Check your email", "b***@e******.org")
      expect(response.body).not_to include("bird@example.org")

      perform_enqueued_jobs { get callback }
      expect(response).to redirect_to(check_page)
      expect(session["warden.user.user.key"]).to be_nil
      expect(emails.size).to eq(1)

      travel 6.minutes
      2.times { perform_enqueued_jobs { get callback } }
      expect(emails.size).to eq(2)
    end

    it "resends the email on request, at most once every five minutes" do
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: } }
      expect(response).to redirect_to(check_page)
      expect(flash[:alert]).to include("a moment ago")
      expect(emails.size).to eq(1)

      travel 6.minutes
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: } }
      expect(flash[:notice]).to include("resent successfully")
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: } }
      expect(flash[:alert]).to include("a moment ago")
      expect(emails.size).to eq(2)
      expect(emails.map { |email| email.body.encoded[/confirmation_token=[\w-]+/] }.uniq.size).to eq(1)
    end

    it "does not resend when another request has just sent the email" do
      travel 6.minutes
      allow(Dbc::ConectaAccess).to receive(:staff?).and_wrap_original do |method, user|
        participant.update!(confirmation_sent_at: Time.current)
        method.call(user)
      end
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: } }
      expect(flash[:alert]).to include("a moment ago")
      expect(emails.size).to eq(1)
    end

    it "lets the participant use a different address" do
      old_token = participant.confirmation_token
      old_cookies = cookies.to_hash
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
      expect(response).to redirect_to("/en/users/sign_in")
      expect(flash[:notice]).to include("If the address can be used")
      expect(participant.reload.email).to eq("robin@example.org")
      expect(emails.last.to).to eq(["robin@example.org"])

      old_cookies.each { |name, value| cookies[name] = value }
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "wren@example.org" } } }
      expect(flash[:alert]).to include("Sign in with Panamá Conecta again")
      expect(participant.reload.email).to eq("robin@example.org")

      perform_enqueued_jobs { get callback }
      follow_redirect!
      expect(response.body).to include("r****@e******.org")
      expect(emails.size).to eq(2)

      get "/en/users/confirmation", params: { confirmation_token: old_token }
      expect(participant.reload).not_to be_confirmed
      get "/en/users/confirmation", params: { confirmation_token: participant.confirmation_token }
      expect(participant.reload).to be_confirmed
    end

    it "sends the confirmation email only after the transaction commits" do
      in_transaction = []
      record = lambda do |*, payload|
        in_transaction << ActiveRecord::Base.connection.current_transaction.joinable? if payload[:job].is_a?(ActionMailer::MailDeliveryJob)
      end
      ActiveSupport::Notifications.subscribed(record, "perform.active_job") do
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
        travel 6.minutes
        perform_enqueued_jobs { get callback }
        travel 6.minutes
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: session["conecta_unconfirmed"]["form_token"] } }
      end
      expect(emails.last(3).map(&:to)).to eq([["robin@example.org"]] * 3)
      expect(in_transaction).to eq([false] * 3)
    end

    it "keeps the address when the previous one is confirmed while the form is sent" do
      allow(Dbc::ConectaAccess).to receive(:staff?).and_wrap_original do |method, user|
        participant.confirm
        method.call(user)
      end
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
      expect(flash[:alert]).to include("Sign in with Panamá Conecta again")
      expect(participant.reload.email).to eq("bird@example.org")
      expect(emails.map(&:to)).not_to include(["robin@example.org"])
    end

    it "keeps the address when the account is blocked while the form is sent" do
      allow(Dbc::ConectaAccess).to receive(:staff?).and_wrap_original do |method, user|
        participant.update!(blocked: true)
        method.call(user)
      end
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
      expect(flash[:alert]).to include("Sign in with Panamá Conecta again")
      expect(participant.reload.email).to eq("bird@example.org")
      expect(emails.map(&:to)).not_to include(["robin@example.org"])
    end

    it "does not confirm a new address with the link sent to the previous one while the form is sent" do
      old_token = participant.confirmation_token
      allow(Decidim::User).to receive(:find_first_by_auth_conditions).and_wrap_original do |method, conditions|
        found = method.call(conditions)
        unless participant.email == "robin@example.org"
          participant.skip_reconfirmation!
          participant.update!(email: "robin@example.org", confirmation_token: nil)
        end
        found
      end
      get "/en/users/confirmation", params: { confirmation_token: old_token }
      expect(response).to redirect_to("/en/users/sign_in")
      expect(flash[:alert]).to include("confirmation link is invalid")
      expect(participant.reload).not_to be_confirmed
      expect(session["warden.user.user.key"]).to be_nil
    end

    it "does not act on a form left open from an earlier sign-in" do
      stale_form_token = form_token
      other = create(:user, organization:, email: "owl@example.org")
      create(:identity, user: other, organization:, provider: "panama_conecta", uid: "e" * 64)
      OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: "e" * 64, info: {})
      perform_enqueued_jobs { get callback }
      expect(response).to redirect_to(check_page)

      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: stale_form_token, user: { email: "robin@example.org" } } }
      expect(flash[:alert]).to include("Sign in with Panamá Conecta again")
      expect(other.reload.email).to eq("owl@example.org")
      expect(participant.reload.email).to eq("bird@example.org")
    end

    it "hides a one-letter name too" do
      participant.skip_reconfirmation!
      participant.update!(email: "a@example.org")
      get check_page
      expect(response.body).to include("a*@e******.org")
    end

    it "answers an address of another account like a free one, also to an older cookie" do
      token = participant.confirmation_token
      accounts = []
      answers = [user.email, "robin@example.org"].map do |email|
        travel 6.minutes
        perform_enqueued_jobs { get callback }
        old_cookies = cookies.to_hash
        page_token = session["conecta_unconfirmed"]["form_token"]
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: page_token, user: { email: } } }
        answer = [response.status, response.location, flash.to_hash, session["conecta_unconfirmed"]]
        accounts << [participant.reload.email, participant.confirmation_token]
        old_cookies.each { |name, value| cookies[name] = value }
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: page_token, user: { email: } } }
        answer += [response.status, response.location, flash.to_hash]
        follow_redirect!
        answer
      end
      expect(answers.first).to eq(answers.last)
      expect(answers.first[2]["notice"]).to include("If the address can be used")
      expect(answers.first.last["alert"]).to include("Sign in with Panamá Conecta again")
      expect(accounts.first).to eq(["bird@example.org", token])
      expect(accounts.last.first).to eq("robin@example.org")
      expect(user.reload.email).not_to eq("robin@example.org")
      expect(emails.map(&:to)).to eq(([["bird@example.org"]] * 3) + [["robin@example.org"]])
    end

    it "answers like a free address when another account takes it at the same moment" do
      token = participant.confirmation_token
      user.skip_reconfirmation!
      allow(Dbc::ConectaAccess).to receive(:staff?).and_wrap_original do |method, account|
        allow(account).to receive(:valid?).and_wrap_original do |valid, *args|
          valid.call(*args).tap { user.update!(email: "robin@example.org") if account.email == "robin@example.org" }
        end
        method.call(account)
      end
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
      expect(response).to redirect_to("/en/users/sign_in")
      expect(flash[:notice]).to include("If the address can be used")
      expect(session["conecta_unconfirmed"]).to be_nil
      expect([participant.reload.email, participant.confirmation_token]).to eq(["bird@example.org", token])
      expect(emails.size).to eq(1)
    end

    it "refuses a badly formed address and ignores spaces around it" do
      ["not-an-address", "robin@example.org\u200B", "bird@example.org\u200B", "robin@\u00A0example.org"].each do |email|
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: } } }
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("We cannot use this address")
        expect(response.body).not_to include("is invalid")
      end
      expect(participant.reload.email).to eq("bird@example.org")

      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "\u00A0Bird@example.org\u00A0" } } }
      expect(flash[:alert]).to include("a moment ago")
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org\u00A0" } } }
      expect(participant.reload.email).to eq("robin@example.org")
      expect(emails.size).to eq(2)
    end

    it "accepts one change of address every five minutes, for a taken address as for a free one" do
      expect(participant).not_to be_confirmed
      change_address = lambda do |email|
        travel 1.second
        perform_enqueued_jobs { get callback }
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: session["conecta_unconfirmed"]["form_token"], user: { email: } } }
      end
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
      expect(participant.reload.email).to eq("robin@example.org")
      ["wren@example.org", user.email].each do |email|
        change_address.call(email)
        expect(response).to redirect_to(check_page)
        expect(flash[:alert]).to include("before changing the address again")
      end

      travel 6.minutes
      change_address.call(user.email)
      expect(flash[:notice]).to include("If the address can be used")
      change_address.call("wren@example.org")
      expect(flash[:alert]).to include("before changing the address again")

      travel 6.minutes
      change_address.call("wren@example.org")
      expect(flash[:notice]).to include("If the address can be used")
      expect(participant.reload.email).to eq("wren@example.org")
      expect(emails.map(&:to).flatten).to eq(%w(bird@example.org robin@example.org robin@example.org robin@example.org wren@example.org))
    end

    it "treats the current address written in other capitals as the same address" do
      participant.skip_reconfirmation!
      participant.email = "Bird@example.org"
      participant.save!(validate: false)
      travel 6.minutes
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "bird@example.org" } } }
      expect(flash[:notice]).to include("resent successfully")
      expect(participant.reload.email).to eq("Bird@example.org")
    end

    it "keeps no confirmation token in the session and removes the page after a change or a confirmation" do
      expect(session["conecta_unconfirmed"].to_s).not_to include(participant.confirmation_token)
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: { email: "robin@example.org" } } }
      expect(session["conecta_unconfirmed"]).to be_nil

      travel 6.minutes
      perform_enqueued_jobs { get callback }
      expect(session["conecta_unconfirmed"]).to be_present
      get "/en/users/confirmation", params: { confirmation_token: participant.reload.confirmation_token }
      expect(participant.reload).to be_confirmed
      expect(session["conecta_unconfirmed"]).to be_nil
    end

    it "sends no email to an account that cannot open the page" do
      travel 6.minutes
      [{ blocked: true }, { blocked: false, admin: true }].each do |attributes|
        participant.update!(attributes)
        perform_enqueued_jobs { get callback }
        expect(response).to redirect_to("/en/users/sign_in")
        expect(flash[:alert]).to include("cannot be activated")
        expect(session["conecta_unconfirmed"]).to be_nil
      end
      expect(emails.size).to eq(1)
    end

    context "and confirmation links expire" do
      before { allow(Decidim::User).to receive(:confirm_within).and_return(3.days) }

      it "sends a new link with every email" do
        first_token = participant.confirmation_token
        travel 6.minutes
        perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token: } }
        expect(flash[:notice]).to include("resent successfully")
        get check_page
        expect(response.body).to include("b***@e******.org")

        travel 4.days
        perform_enqueued_jobs { get callback }
        expect(response).to redirect_to(check_page)
        tokens = emails.map { |email| email.html_part.body.decoded[/confirmation_token=([\w-]+)/, 1] }
        expect(tokens.uniq.size).to eq(3)
        expect(tokens.first).to eq(first_token)

        get "/en/users/confirmation", params: { confirmation_token: tokens.second }
        expect(participant.reload).not_to be_confirmed
        get "/en/users/confirmation", params: { confirmation_token: tokens.last }
        expect(participant.reload).to be_confirmed
      end
    end

    shared_examples "a closed page" do
      it "shows the ordinary page and keeps the address" do
        get check_page
        expect(response.body).to include("Resend confirmation instructions")
        expect(response.body).not_to include("b***@e******.org")

        perform_enqueued_jobs { post "/en/users/confirmation", params: new_address }
        expect(response).to redirect_to("/en/users/sign_in")
        expect(flash[:alert]).to include("Sign in with Panamá Conecta again")
        expect(participant.reload.email).to eq("bird@example.org")
        expect(emails.size).to eq(1)
      end
    end

    context "and the page is opened in another browser" do
      before do
        reset!
        host! organization.host
      end

      it_behaves_like "a closed page"
    end

    context "and fifteen minutes have passed since the sign-in" do
      before { travel 16.minutes }

      it_behaves_like "a closed page"
    end

    context "and the account belongs to staff" do
      before { participant.update!(admin: true) }

      it_behaves_like "a closed page"
    end

    context "and the account is blocked" do
      before { participant.update!(blocked: true) }

      it_behaves_like "a closed page"
    end

    context "and the account is in another organization" do
      before { participant.update!(organization: create(:organization)) }

      it_behaves_like "a closed page"
    end

    context "and someone else signs in from the same browser" do
      before do
        other = create(:user, :confirmed, organization:)
        create(:identity, user: other, organization:, provider: "panama_conecta", uid: "e" * 64)
        OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: "e" * 64, info: {})
        get callback
        expect(session["warden.user.user.key"]).to be_present
      end

      it_behaves_like "a closed page"
    end

    context "and a staff member signs in with a password from the same browser" do
      before do
        user.update!(admin: true)
        post "/staff/sign_in", params: { user: { email: user.email, password: } }
        expect(session["warden.user.user.key"]).to be_present
      end

      it_behaves_like "a closed page"
    end

    context "and a system administrator signs in from the same browser" do
      before do
        admin = Decidim::System::Admin.create!(email: "system@example.org", password:, password_confirmation: password)
        post "/system/admins/sign_in", params: { admin: { email: admin.email, password: } }
        expect(session["warden.user.admin.key"]).to be_present
      end

      it_behaves_like "a closed page"
    end

    it "sends the email from the ordinary form at most once every five minutes, with the same answer as for any address" do
      reset!
      host! organization.host
      post "/en/users/confirmation", params: { user: { email: "nobody@example.org" } }
      unknown_address = [response.location, flash.to_hash]

      perform_enqueued_jobs { post "/en/users/confirmation", params: { user: { email: " Bird@example.org" } } }
      expect([response.location, flash.to_hash]).to eq(unknown_address)
      expect(emails.size).to eq(1)

      travel 6.minutes
      2.times do
        perform_enqueued_jobs { post "/en/users/confirmation", params: { user: { email: "bird@example.org" } } }
        expect([response.location, flash.to_hash]).to eq(unknown_address)
      end
      expect(emails.size).to eq(2)
    end

    it "re-reads the account under the lock before sending from the ordinary form" do
      reset!
      host! organization.host
      [-> { participant.update!(confirmation_sent_at: Time.current) }, -> { participant.update!(blocked: true) }].each do |other_request|
        travel 6.minutes
        allow(Dbc::ResendConectaConfirmation).to receive(:call).and_wrap_original do |method, account|
          other_request.call
          method.call(account)
        end
        perform_enqueued_jobs { post "/en/users/confirmation", params: { user: { email: "bird@example.org" } } }
        expect(flash[:notice]).to include("If your email address exists")
      end
      expect(emails.size).to eq(1)
    end

    it "treats an address that is not a form field like an empty one" do
      perform_enqueued_jobs { post "/en/users/confirmation", params: { form_token:, user: "x" } }
      expect(flash[:alert]).to include("a moment ago")
      expect(participant.reload.email).to eq("bird@example.org")

      reset!
      host! organization.host
      post "/en/users/confirmation", params: { user: { email: "" } }
      empty_address = [response.location, flash.to_hash]
      post "/en/users/confirmation", params: { user: "x" }
      expect([response.location, flash.to_hash]).to eq(empty_address)
    end
  end

  context "when the email from Panamá Conecta is used" do
    let(:emails) { ActionMailer::Base.deliveries }
    let(:setup_token) { Nokogiri::HTML(response.body).at_css("[name='user[pending_oauth_token]']")["value"] }
    let(:staff) { create(:user, :admin, :confirmed, organization:) }

    before do
      allow(Dbc::PanamaConectaVerification).to receive(:use_email?).and_return(true)
      OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: marker, info: { email: "bird@example.org" })
    end

    def complete_setup(**fields)
      perform_enqueued_jobs { post "/en/omniauth_registrations", params: { user: { pending_oauth_token: setup_token, nickname: "green_bird", tos_agreement: "1" }.merge(fields) } }
    end

    it "creates a confirmed account with that email, sends no confirmation email and signs the participant in" do
      get "/en?tab=recent"
      get "/en/users/sign_in"
      expect(Nokogiri::HTML(response.body).css(".callout").text).to include("We use your email from Panamá Conecta in order to create and account")
      get callback
      expect(response.body).to include("My made-up name", "We store your email from Panamá Conecta")
      expect(response.body).not_to include("user[email]", "bird@example.org")
      complete_setup(email: "intruder@example.org")

      participant = organization.users.find_by!(email: "bird@example.org")
      expect(response).to redirect_to("/en?tab=recent")
      expect(session["warden.user.user.key"]).to be_present
      expect(participant).to be_confirmed
      expect(participant.identities.pluck(:uid)).to eq([marker])
      expect(Decidim::Authorization.find_by(user: participant, name: "panama_conecta_handler")).to be_granted
      expect([participant.name, participant.nickname]).to eq(%w(green_bird green_bird))
      expect(Decidim::User.where(email: "intruder@example.org")).to be_empty
      expect(emails.map(&:subject)).not_to include("Confirmation instructions")
      expect(session["conecta_unconfirmed"]).to be_nil
    end

    it "keeps nothing else from Panamá Conecta" do
      OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(
        provider: "panama_conecta", uid: marker,
        info: { email: "bird@example.org", name: "Real Name", nickname: "real_name" },
        extra: { raw_info: { "nombre_completo" => "Real Name" } }
      )
      get callback
      complete_setup(email: "")

      participant = organization.users.find_by!(email: "bird@example.org")
      expect([participant.name, participant.nickname]).to eq(%w(green_bird green_bird))
      expect(participant.attributes.to_s).not_to include("Real Name", "real_name")
    end

    it "keeps the email out of the cache" do
      cache = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(cache)
      get callback
      expect(cache.read("decidim/omniauth_registration/raw_data/#{setup_token}")).to be_nil
      allow(Rails.logger).to receive(:warn).and_call_original
      complete_setup

      expect(organization.users.find_by!(email: "bird@example.org")).to be_confirmed
      expect(Rails.logger).not_to have_received(:warn).with(/raw_data/)
    end

    it "neither keeps nor uses the email when verifying a signed-in account" do
      sign_in user
      post "/en/authorizations", params: { handler: "panama_conecta_handler" }
      expect(session[Dbc::PanamaConectaVerification::SESSION_KEY]).to be_present
      get callback

      expect(Decidim::Authorization.find_by!(user:, name: "panama_conecta_handler").unique_id).to eq(marker)
      expect(user.reload.email).not_to eq("bird@example.org")
      expect(session["omniauth_registration"]).to be_nil
      expect(Decidim::User.where(email: "bird@example.org")).to be_empty
    end

    it "asks for an email and its confirmation when Panamá Conecta sends none" do
      OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: marker, info: {})
      get callback
      expect(response.body).to include("user[email]", "We do not store your name, cédula number, email")
      complete_setup(email: "robin@example.org")

      expect(response).to redirect_to("/en/users/confirmation/new")
      expect(organization.users.find_by!(email: "robin@example.org")).not_to be_confirmed
      expect(emails.map(&:to)).to eq([["robin@example.org"]])
    end

    it "keeps today's flow and texts when the setting is off, even for an email left in the session" do
      get callback
      allow(Dbc::PanamaConectaVerification).to receive(:use_email?).and_return(false)
      complete_setup(email: "robin@example.org")

      expect(response).to redirect_to("/en/users/confirmation/new")
      expect(organization.users.pluck(:email)).to eq(["robin@example.org"])
      get "/en/users/sign_in"
      expect(Nokogiri::HTML(response.body).css(".callout").text).to include("We do not store your name, email or cédula number")
    end

    it "does not attach the identity to an existing participant or staff account with that email" do
      participant = create(:user, :confirmed, organization:)
      [[participant, :email], [staff, :email], [participant, :unconfirmed_email]].each do |account, column|
        original = account.reload[column]
        account.skip_reconfirmation!
        account.update!(column => "bird@example.org")
        get callback
        expect(response).to redirect_to("/en/users/sign_in")
        expect(flash[:alert]).to eq("We could not complete your sign-up. Please contact the organization.")
        expect(session["omniauth_registration"]).to be_nil
        expect(account.reload.identities).to be_empty
        account.skip_reconfirmation!
        account.update!(column => original)
      end
      expect(Decidim::Identity.count).to eq(0)
      expect(session["warden.user.user.key"]).to be_nil
    end

    it "refuses the email when an account takes it before the sign-up is sent" do
      get callback
      create(:user, :confirmed, organization:, email: "bird@example.org")
      complete_setup

      expect(response).to redirect_to("/en/users/sign_in")
      expect(flash[:alert]).to include("Please contact the organization")
      expect(Decidim::Identity.count).to eq(0)
      expect(session["warden.user.user.key"]).to be_nil
    end

    it "rolls everything back when a staff account takes the email at the same moment" do
      accepted_tos_version = staff.reload.accepted_tos_version
      get callback
      allow(Decidim::CreateOmniauthRegistration).to receive(:call).and_wrap_original do |method, *args, &block|
        staff.skip_reconfirmation!
        staff.update!(email: "bird@example.org")
        method.call(*args, &block)
      end
      complete_setup

      expect(response).to redirect_to("/en/users/sign_in")
      expect(flash[:alert]).to include("Please contact the organization")
      expect(Decidim::Identity.count).to eq(0)
      expect(Decidim::Authorization.count).to eq(0)
      expect(staff.reload.email).not_to eq("bird@example.org")
      expect(staff.accepted_tos_version).to eq(accepted_tos_version)
      expect(session["warden.user.user.key"]).to be_nil
    end

    it "creates a separate account when the email belongs to an account in another organization" do
      other = create(:user, :admin, :confirmed, email: "bird@example.org")
      get callback
      expect(response.body).to include("My made-up name")
      complete_setup

      expect(session["warden.user.user.key"]).to be_present
      expect(organization.users.find_by!(email: "bird@example.org")).to be_confirmed
      expect(other.reload.identities).to be_empty
      expect(Decidim::Identity.find_by!(uid: marker).organization).to eq(organization)
    end

    it "creates one account when an older cookie sends the sign-up again" do
      get callback
      old_cookies = cookies.to_hash
      token = setup_token
      complete_setup
      reset!
      host! organization.host
      old_cookies.each { |name, value| cookies[name] = value }
      perform_enqueued_jobs { post "/en/omniauth_registrations", params: { user: { pending_oauth_token: token, nickname: "red_bird", tos_agreement: "1" } } }

      expect(organization.users.pluck(:email, :nickname)).to eq([%w(bird@example.org green_bird)])
      expect(Decidim::Identity.count).to eq(1)
    end

    it "does not change the email of a returning participant or confirm one who has not confirmed" do
      allow(Dbc::PanamaConectaVerification).to receive(:use_email?).and_return(false)
      get callback
      complete_setup(email: "robin@example.org")
      allow(Dbc::PanamaConectaVerification).to receive(:use_email?).and_return(true)
      participant = organization.users.find_by!(email: "robin@example.org")

      OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: marker, info: { email: "robin@example.org" })
      get callback
      expect(response).to redirect_to("/en/users/confirmation/new")
      expect(participant.reload).not_to be_confirmed

      participant.confirm
      OmniAuth.config.mock_auth[:panama_conecta] = OmniAuth::AuthHash.new(provider: "panama_conecta", uid: marker, info: { email: "bird@example.org" })
      get callback
      expect(session["warden.user.user.key"]).to be_present
      expect(participant.reload.email).to eq("robin@example.org")
      expect(organization.users.count).to eq(1)
    end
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

      expect(response).to redirect_to("/en/users/confirmation/new")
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
