# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Admin meeting attendee check-in" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:component) { create(:meeting_component, :published, organization:, settings: { require_registration_approval: true, registration_code_enabled: true }) }
  let(:meeting) { create(:meeting, :published, :online, :with_registrations_enabled, component:) }
  let(:path) { "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}/manage/meetings/#{meeting.id}/registrations_attendees" }

  before do
    host! organization.host
    sign_in create(:user, :admin, :confirmed, organization:)
  end

  it "disables and rejects check-in for interest and declined registrations" do
    interest = create(:registration, meeting:)
    declined = create(:registration, meeting:, approval_status: :declined)

    get path
    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_link("Review registrations", href: path.sub(/registrations_attendees\z/, "registrations/approval"))
    expect(page).to have_css("th", exact_text: "Approval status")
    expect(page).to have_css("th", exact_text: "Attendance status")
    expect(page.find("tr[data-id='#{interest.id}']")).to have_css("td", exact_text: "Interest")
    expect(page.find("tr[data-id='#{declined.id}']")).to have_css("td", exact_text: "Declined")
    [interest, declined].each do |registration|
      expect(page).to have_no_link(href: "#{path}/#{registration.id}/mark_as_attendee")

      put "#{path}/#{registration.id}/mark_as_attendee"
      expect(response).to redirect_to(path)
      expect(flash[:alert]).to eq("Only confirmed registrations can be marked as attended.")
      expect(registration.reload.validated_at).to be_nil
    end
  end

  it "marks a confirmed registration as attended and safely rejects another check-in" do
    confirmed = create(:registration, meeting:, approval_status: :confirmed)
    check_in_path = "#{path}/#{confirmed.id}/mark_as_attendee"

    put check_in_path
    expect(response).to redirect_to(path)
    expect(confirmed.reload).to be_validated

    expect { put check_in_path }.not_to(change { confirmed.reload.validated_at })
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Registration already marked as attended.", "validate_meeting_registration_code")
  end
end
