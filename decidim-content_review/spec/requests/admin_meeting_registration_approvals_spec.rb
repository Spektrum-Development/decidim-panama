# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Admin meeting registration approvals" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:admin) { create(:user, :admin, :confirmed, organization:) }
  let(:approval_required) { true }
  let(:component) { create(:meeting_component, :published, organization:, settings: { require_registration_approval: approval_required, registration_code_enabled: false }) }
  let(:meeting) { create(:meeting, :published, :upcoming, :online, :with_registrations_enabled, component:, available_slots: 4, reserved_slots: 1) }
  let(:meeting_path) { "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}/manage/meetings/#{meeting.id}" }
  let(:approval_path) { "#{meeting_path}/registrations/approval" }

  before { host! organization.host }

  it "links from registration settings and displays filtered registrations with totals for every status" do
    sign_in admin
    interest = create(:registration, meeting:)
    confirmed = create(:registration, meeting:, approval_status: :confirmed)
    declined = create(:registration, meeting:, approval_status: :declined)

    get "#{meeting_path}/registrations/edit"
    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_link("Review registrations", href: approval_path)

    get approval_path, params: { status_filter: "interest" }
    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_select("Status", selected: "Interest")
    expect(page).to have_css("dl div", text: /Interest\s+1/)
    expect(page).to have_css("dl div", text: /Confirmed\s+1/)
    expect(page).to have_css("dl div", text: /Declined\s+1/)
    expect(page).to have_text(interest.user.email)
    expect(page).to have_no_text(confirmed.user.email)
    expect(page).to have_no_text(declined.user.email)
    expect(page).to have_button("Confirm registration")
    expect(page).to have_button("Confirm selected")
    expect(page).to have_button("Decline selected")
  end

  it "confirms a single request without changing selected rows, check-in, or public visibility" do
    sign_in admin
    interest, other = create_list(:registration, 2, meeting:)

    patch approval_path, params: { confirm_id: interest.id, registration_ids: [other.id], status_filter: "interest" }

    expect(response).to redirect_to("#{approval_path}?status_filter=interest")
    expect(interest.reload).to be_approval_confirmed
    expect(interest).not_to be_validated
    expect(interest).not_to be_public_participation
    expect(other.reload).to be_approval_interest

    expect do
      patch approval_path, params: { confirm_id: interest.id }
    end.not_to(change { interest.reload.updated_at })
    expect(flash[:notice]).to eq("The selected registrations already have that status.")
  end

  it "confirms and declines selected requests in bulk" do
    sign_in admin
    first, second, third, fourth = create_list(:registration, 4, meeting:)

    patch approval_path, params: { decision: "confirmed", registration_ids: [first.id, second.id] }
    expect(response).to have_http_status(:see_other)
    expect([first.reload, second.reload]).to all(be_approval_confirmed)

    patch approval_path, params: { decision: "declined", registration_ids: [third.id, fourth.id] }
    expect(response).to have_http_status(:see_other)
    expect([third.reload, fourth.reload]).to all(be_approval_declined)
  end

  it "keeps the whole selection pending if confirmations exceed capacity" do
    sign_in admin
    create_list(:registration, 2, meeting:, approval_status: :confirmed)
    first, second = create_list(:registration, 2, meeting:)

    patch approval_path, params: { decision: "confirmed", registration_ids: [first.id, second.id] }

    expect(flash[:alert]).to include("not enough available places")
    expect([first.reload, second.reload]).to all(be_approval_interest)
  end

  it "leaves pending and already-decided registrations unchanged when the selection conflicts" do
    sign_in admin
    interest = create(:registration, meeting:)
    confirmed = create(:registration, meeting:, approval_status: :confirmed)

    patch approval_path, params: { decision: "declined", registration_ids: [interest.id, confirmed.id] }

    expect(flash[:alert]).to include("Select pending registrations")
    expect(interest.reload).to be_approval_interest
    expect(confirmed.reload).to be_approval_confirmed
  end

  it "rejects a mixed selection from another meeting or organization" do
    sign_in admin
    interest = create(:registration, meeting:)
    unrelated = create(:registration)

    patch approval_path, params: { decision: "declined", registration_ids: [interest.id, unrelated.id] }

    expect(flash[:alert]).to include("from this meeting")
    expect([interest.reload, unrelated.reload]).to all(be_approval_interest)
  end

  it "denies participants access to the list and update" do
    interest = create(:registration, meeting:)
    sign_in interest.user

    get approval_path
    expect(response).not_to have_http_status(:ok)

    patch approval_path, params: { confirm_id: interest.id }
    expect(interest.reload).to be_approval_interest
  end

  it "exports questionnaire responses and approval status without exposing pending codes" do
    sign_in admin
    interest = create(:registration, meeting:)
    question = create(:questionnaire_question, questionnaire: meeting.questionnaire, question_type: :short_response)
    create(:response, user: interest.user, questionnaire: meeting.questionnaire, question:, body: "I would like to participate")

    get "#{meeting_path}/registrations/export.JSON"

    expect(response).to have_http_status(:ok)
    exported_registration = JSON.parse(response.body).sole
    expect(exported_registration).to include("approval_status" => "interest", "code" => nil)
    expect(exported_registration.fetch("registration_form_responses").values).to include("I would like to participate")
    expect(response.body).not_to include(interest.code)
  end

  context "with approval disabled" do
    let(:approval_required) { false }

    it "hides the review entry point and rejects its routes" do
      sign_in admin
      interest = create(:registration, meeting:)

      get "#{meeting_path}/registrations/edit"
      expect(Capybara.string(response.body)).to have_no_link("Review registrations")

      get approval_path
      expect(response).to have_http_status(:not_found)

      patch approval_path, params: { confirm_id: interest.id }
      expect(response).to have_http_status(:not_found)
      expect(interest.reload).to be_approval_interest
    end
  end
end
