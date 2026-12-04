# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Meeting registration interest" do
  let(:organization) { create(:organization, default_locale: "en") }
  let(:participant) { create(:user, :confirmed, organization:) }
  let(:component) { create(:meeting_component, :published, organization:, settings: { require_registration_approval: true, registration_code_enabled: false }) }
  let(:meeting) { create(:meeting, :published, :upcoming, :online, :with_registrations_enabled, component:, registration_form_enabled: false, registration_terms: { en: "Meeting registration terms" }) }
  let(:meeting_path) { "/en/processes/#{component.participatory_space.slug}/f/#{component.id}/meetings/#{meeting.id}" }

  it "registers and withdraws interest through the meeting dialogs" do
    switch_to_host(organization.host)
    login_as participant, scope: :user
    visit meeting_path

    click_on "Register your interest"
    within("#meeting-registration-confirm-#{meeting.id}") do
      expect(page).to have_text("Submitting this form does not guarantee a place")
      expect(page).to have_text("Meeting registration terms")
      expect(page).to have_no_field("Show my attendance publicly", visible: :all)
      click_button "Register your interest"
    end

    expect(page).to have_text("Your interest has been registered. Your place is not confirmed yet.")
    expect(page).to have_no_selector("#RegistrationQRCodeDialog", visible: :all)
    refresh
    expect(page).to have_text("Your interest has been registered. Your place is not confirmed yet.")

    click_on "Withdraw interest"
    within("#meeting-cancelation-confirm-#{meeting.id}") do
      expect(page).to have_text("Do you want to withdraw your interest in this meeting?")
      click_button "Withdraw interest"
    end

    expect(page).to have_text("Your interest in this meeting has been withdrawn.")
    expect(page).to have_no_text("Your interest has been registered.")
    expect(meeting.registrations.exists?(user: participant)).to be(false)
  end
end
