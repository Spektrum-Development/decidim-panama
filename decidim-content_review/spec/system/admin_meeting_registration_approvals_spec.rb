# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Review meeting registrations" do
  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:admin) { create(:user, :admin, :confirmed, organization:) }
  let(:component) { create(:meeting_component, :published, organization:, settings: { require_registration_approval: true }) }
  let(:meeting) { create(:meeting, :published, :upcoming, :online, :with_registrations_enabled, component:, available_slots: 0) }

  it "applies a bulk decision to the selected requests and keeps the status filter" do
    selected_user = create(:user, :confirmed, organization:, name: "Alex Vargas")
    other_user = create(:user, :confirmed, organization:, name: "Robin Garcia")
    selected = create(:registration, meeting:, user: selected_user)
    other = create(:registration, meeting:, user: other_user)

    switch_to_host(organization.host)
    login_as admin, scope: :user
    visit "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}/manage/meetings/#{meeting.id}/registrations/edit"
    click_link "Review registrations"
    select "Interest", from: "Status"
    click_button "Filter"

    check "Select Alex Vargas"
    click_button "Decline selected"

    expect(page).to have_text("Registration decisions saved.")
    expect(page).to have_select("Status", selected: "Interest")
    expect(page).to have_no_text(selected_user.email)
    expect(page).to have_text(other_user.email)
    expect(selected.reload).to be_approval_declined
    expect(other.reload).to be_approval_interest
  end
end
