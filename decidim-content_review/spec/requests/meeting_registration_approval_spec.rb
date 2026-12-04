# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Meeting registration approval" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:participant) { create(:user, :confirmed, organization:) }
  let(:approval_required) { true }
  let(:component) { create(:meeting_component, :published, organization:, settings: { require_registration_approval: approval_required, registration_code_enabled: true }) }
  let(:meeting) { create(:meeting, :published, :upcoming, :online, :with_registrations_enabled, component:, available_slots: 2, reserved_slots: 0, registration_form_enabled: false) }
  let(:meeting_path) { "/en/processes/#{component.participatory_space.slug}/f/#{component.id}/meetings/#{meeting.id}" }

  before { host! organization.host }

  it "keeps ordinary registration for participant-authored meetings" do
    meeting.update!(author: create(:user, :confirmed, organization:))
    sign_in participant

    get meeting_path
    expect(response.body).not_to include("Register your interest")

    expect do
      post "#{meeting_path}/registration"
    end.to have_enqueued_mail(Decidim::Meetings::RegistrationMailer, :confirmation)
    expect(meeting.registrations.find_by!(user: participant)).to be_registered
  end

  it "awards one point on confirmation and reverses only that point on cancellation" do
    sign_in participant
    Decidim::Gamification.set_score(participant, :attended_meetings, 2)

    post "#{meeting_path}/registration"
    registration = meeting.registrations.find_by!(user: participant)
    expect(attendance_score).to eq(2)

    2.times { Decidim::ContentReview::ReviewMeetingRegistrations.call(meeting, [registration.id], "confirmed") }
    expect(attendance_score).to eq(3)

    delete "#{meeting_path}/registration"
    expect(attendance_score).to eq(2)
    expect(meeting.registrations.exists?(registration.id)).to be(false)
  end

  it "preserves historical points when confirming and cancelling a migrated registration" do
    sign_in participant
    Decidim::Gamification.set_score(participant, :attended_meetings, 2)
    registration = create(:registration, meeting:, user: participant, attendance_score_awarded: nil)

    Decidim::ContentReview::ReviewMeetingRegistrations.call(meeting, [registration.id], "confirmed")
    expect(registration.reload).to be_approval_confirmed
    expect(attendance_score).to eq(2)

    delete "#{meeting_path}/registration"
    expect(attendance_score).to eq(2)
  end

  it "preserves other points when approval is disabled before withdrawing interest" do
    sign_in participant
    Decidim::Gamification.set_score(participant, :attended_meetings, 2)
    post "#{meeting_path}/registration"
    component.update!(settings: component.settings.to_h.merge(require_registration_approval: false))

    delete "#{meeting_path}/registration"
    expect(attendance_score).to eq(2)
    expect(meeting.registrations.exists?(user: participant)).to be(false)
  end

  def attendance_score
    Decidim::Gamification.status_for(participant, :attended_meetings).score
  end

  it "registers interest without sending a confirmation, exposing the code, or making the participant public" do
    sign_in participant
    allow(Decidim::EventsManager).to receive(:publish).and_call_original

    expect do
      post "#{meeting_path}/registration", params: { public_participation: "1" }
    end.not_to have_enqueued_mail(Decidim::Meetings::RegistrationMailer, :confirmation)
    expect(response).to have_http_status(:redirect)

    registration = meeting.registrations.find_by!(user: participant)
    expect(registration).to be_approval_interest
    expect(registration).not_to be_public_participation
    expect(registration).not_to be_validated
    expect(meeting.remaining_slots).to eq(2)
    expect(meeting.public_participants).not_to include(participant)
    expect(Decidim::EventsManager).not_to have_received(:publish).with(hash_including(event: "decidim.events.meetings.meeting_registration_confirmed"))
    expect(Decidim::Meetings::DownloadYourDataRegistrationSerializer.new(registration).serialize).not_to have_key(:code)

    get meeting_path
    expect(response.body).not_to include("RegistrationQRCodeDialog", registration.code)
  end

  it "stores registration questionnaire responses while saving interest" do
    sign_in participant
    meeting.update!(registration_form_enabled: true)
    questionnaire = meeting.questionnaire
    question = create(:questionnaire_question, questionnaire:, question_type: :short_response, body: { en: "Why are you interested?" })

    get "#{meeting_path}/registration/join"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Submitting this form does not guarantee a place", "questionnaire_tos_agreement", question.body.fetch("en"))
    expect(response.body).not_to include("questionnaire_public_participation")

    post "#{meeting_path}/registration/respond", params: {
      questionnaire: { tos_agreement: "1", responses: { "0" => { question_id: question.id, body: "My registration response" } } }
    }

    expect(response).to have_http_status(:redirect)
    expect(questionnaire.responses.find_by!(user: participant).body).to eq("My registration response")
    expect(meeting.registrations.find_by!(user: participant)).to be_approval_interest
    follow_redirect!
    expect(response.body).to include("Your interest has been registered.")
    expect(flash[:notice]).to be_nil
  end

  it "uses the organization's Spanish Term Customizer text for the pending message" do
    sign_in participant
    create(:registration, meeting:, user: participant)

    path = meeting_path.sub(%r{\A/en/}, "/es/")
    get path
    expect(response.body).to include("Hemos registrado tu interés.")

    translation_set = create(:translation_set, organization:)
    create(:translation, translation_set:, locale: :es, key: "decidim.content_review.meeting_registration.interest_pending", value: "Tu solicitud está pendiente de revisión.")

    get path
    expect(response.body).to include("Tu solicitud está pendiente de revisión.")
  end

  it "counts only confirmed registrations and checks attendance separately" do
    interest = create(:registration, meeting:, user: participant, public_participation: true)
    declined = create(:registration, meeting:, approval_status: :declined, public_participation: true)
    confirmed = create(:registration, meeting:, approval_status: :confirmed, public_participation: true)
    private_confirmation = create(:registration, meeting:, approval_status: :confirmed)

    expect(meeting.remaining_slots).to eq(0)
    expect(meeting).not_to have_available_slots
    expect(meeting.public_participants).to contain_exactly(confirmed.user)
    expect(private_confirmation).not_to be_public_participation
    expect(confirmed).not_to be_validated

    expect { Decidim::Meetings::Admin::MarkAsAttendee.call(interest) }.to broadcast(:invalid)
    expect(interest.reload.validated_at).to be_nil

    [interest, declined].each do |registration|
      form = Decidim::Meetings::Admin::ValidateRegistrationCodeForm.from_params(code: registration.code).with_context(meeting:)
      expect(form).not_to be_valid
    end

    form = Decidim::Meetings::Admin::ValidateRegistrationCodeForm.from_params(code: confirmed.code).with_context(meeting:)
    expect { Decidim::Meetings::Admin::ValidateRegistrationCode.call(form, meeting) }.to broadcast(:ok)
    expect(confirmed.reload).to be_validated
    expect(confirmed).to be_approval_confirmed
    expect { Decidim::Meetings::Admin::MarkAsAttendee.call(private_confirmation) }.to broadcast(:ok)
    expect(private_confirmation.reload).to be_validated
  end

  it "does not promote a legacy waitlist entry while approval is enabled" do
    registration = create(:registration, meeting:, status: :waiting_list)

    expect { Decidim::Meetings::PromoteFromWaitlistJob.perform_now(meeting.id) }.not_to have_enqueued_mail(Decidim::Meetings::RegistrationMailer, :confirmation)

    expect(registration.reload.status).to eq("waiting_list")
    expect(registration).to be_approval_interest
    expect(meeting.remaining_slots).to eq(2)
  end

  it "does not render a registration QR code after approval" do
    sign_in participant
    create(:registration, meeting:, user: participant, approval_status: :confirmed)

    get meeting_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("RegistrationQRCodeDialog")
  end

  context "with approval disabled" do
    let(:approval_required) { false }

    it "continues confirming registrations and counting them toward capacity" do
      sign_in participant

      get meeting_path
      expect(response.body).to include("public_participation")
      expect(response.body).not_to include("Register your interest")

      expect do
        post "#{meeting_path}/registration", params: { public_participation: "1" }
      end.to have_enqueued_mail(Decidim::Meetings::RegistrationMailer, :confirmation)

      registration = meeting.registrations.find_by!(user: participant)
      expect(registration).to be_approval_interest
      expect(registration).to be_registered
      expect(meeting.remaining_slots).to eq(1)
      expect(meeting.public_participants).to include(participant)
    end
  end
end
