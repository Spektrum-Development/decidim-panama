# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Meeting registration notifications" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:participant) { create(:user, :confirmed, organization:, locale: "en") }
  let(:admin) { create(:user, :admin, :confirmed, organization:) }
  let(:component) { create(:meeting_component, :published, organization:, settings: { require_registration_approval: true, registration_code_enabled: true }) }
  let(:meeting) do
    create(:meeting, :published, :upcoming, :online, :with_registrations_enabled, component:, registration_form_enabled: false,
                                                                                  title: { en: "Coastal planning", es: "Planificación costera" })
  end
  let(:meeting_path) { "/en/processes/#{component.participatory_space.slug}/f/#{component.id}/meetings/#{meeting.id}" }
  let(:approval_path) { "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}/manage/meetings/#{meeting.id}/registrations/approval" }

  before { host! organization.host }

  it "sends a dedicated email and in-app notification for interest" do
    sign_in participant

    messages = capture_emails do
      perform_enqueued_jobs { post "#{meeting_path}/registration" }
    end
    registration = meeting.registrations.find_by!(user: participant)
    message = messages.sole

    expect(message.subject).to eq("Interest received for Coastal planning")
    expect(message.text_part.decoded).to include("Your place is not confirmed yet.")
    expect(message.html_part.decoded).not_to include(registration.code)
    expect(message.text_part.decoded).not_to include(registration.code)
    expect(message.attachments).to be_empty
    expect(notification_for("interest").extra).not_to have_key("registration_code")

    get "/en/notifications"
    expect(response.body).to include("Your interest in Coastal planning has been registered. Your place is not confirmed yet.")
  end

  it "delivers confirmation once with a text code and a calendar event matching the meeting" do
    registration = create(:registration, meeting:, user: participant)
    sign_in admin

    messages = capture_emails do
      perform_enqueued_jobs do
        2.times { patch approval_path, params: { confirm_id: registration.id } }
      end
    end

    message = messages.sole
    expect(message.subject).to eq("Registration confirmed for Coastal planning")
    expect(message.text_part.decoded).to include("Registration code: #{registration.code}")
    expect(message.html_part.decoded).to include("Registration code: #{registration.code}")
    expect(message.html_part.decoded).not_to match(/qr-code|qr-code-image|data:image/i)
    attachment = message.attachments.sole
    expect(attachment.filename).to end_with(".ics")
    expect(attachment.mime_type).to eq("text/calendar")
    event = Icalendar::Calendar.parse(attachment.decoded).sole.events.sole
    expect(event.summary.to_s).to eq("Coastal planning")
    expect(event.dtstart.to_time.to_i).to eq(meeting.start_time.to_i)
    expect(event.dtend.to_time.to_i).to eq(meeting.end_time.to_i)
    expect(URI.parse(event.url.to_s).path).to eq(meeting_path)
    expect(notification_for("confirmed").extra).to include("registration_code" => registration.code)

    sign_in participant
    get meeting_path
    expect(response.body).to include("Your place at this meeting is confirmed.", "Registration code: #{registration.code}")
    expect(response.body).not_to include("RegistrationQRCodeDialog")

    get "/en/notifications"
    expect(response.body).to include("Your place at Coastal planning is confirmed.", "Registration code: #{registration.code}")
  end

  it "delivers decline once with no code or calendar attachment" do
    registration = create(:registration, meeting:, user: participant)
    sign_in admin

    messages = capture_emails do
      perform_enqueued_jobs do
        2.times { patch approval_path, params: { decision: "declined", registration_ids: [registration.id] } }
      end
    end

    message = messages.sole
    expect(message.subject).to eq("Registration update for Coastal planning")
    expect(message.text_part.decoded).to include("we are unable to offer you a place")
    expect(message.text_part.decoded).not_to include(registration.code)
    expect(message.html_part.decoded).not_to include(registration.code)
    expect(message.attachments).to be_empty
    expect(notification_for("declined").extra).not_to have_key("registration_code")

    sign_in participant
    get meeting_path
    expect(response.body).to include("Thank you for your interest in this meeting.")
    expect(response.body).not_to include(registration.code, "RegistrationQRCodeDialog", "Withdraw interest")

    get "/en/notifications"
    expect(response.body).to include("Thank you for your interest in Coastal planning.")
    expect(response.body).not_to include(registration.code)
  end

  it "renders Spanish mail and notification overrides through Term Customizer" do
    participant.update!(locale: "es")
    registration = create(:registration, meeting:, user: participant)
    set = create(:translation_set, organization:)
    create(:translation, translation_set: set, locale: :es, key: "decidim.content_review.meeting_registration.email.confirmed.subject", value: "Confirmación para %{meeting_title}")
    create(:translation, translation_set: set, locale: :es, key: "decidim.content_review.meeting_registration.email.confirmed.body", value: "Tu plaza ha sido reservada.")
    create(:translation, translation_set: set, locale: :es, key: "decidim.events.content_review.meeting_registration.confirmed.notification_title", value: "Tu plaza en %{meeting_title} está reservada.")
    sign_in admin

    messages = capture_emails do
      perform_enqueued_jobs { patch approval_path, params: { confirm_id: registration.id } }
    end
    expect(messages.sole.subject).to eq("Confirmación para Planificación costera")
    expect(messages.sole.text_part.decoded).to include("Tu plaza ha sido reservada.", "Código de inscripción: #{registration.code}")

    sign_in participant
    get "/es/notifications"
    expect(response.body).to include("Tu plaza en Planificación costera está reservada.")
  end

  it "does not deliver an approval that is rolled back" do
    registration = create(:registration, meeting:, user: participant)

    messages = capture_emails do
      perform_enqueued_jobs do
        meeting.transaction(requires_new: true) do
          Decidim::ContentReview::ReviewMeetingRegistrations.call(meeting, [registration.id], "confirmed")
          raise ActiveRecord::Rollback
        end
      end
    end

    expect(messages).to be_empty
    expect(Decidim::Notification.where(user: participant, resource: meeting)).to be_empty
    expect(registration.reload).to be_approval_interest
  end

  def notification_for(status)
    Decidim::Notification.where(user: participant, resource: meeting, event_name: "decidim.events.content_review.meeting_registration.#{status}").sole
  end
end
