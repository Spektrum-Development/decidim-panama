# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Content Review meetings" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:admin) { create(:user, :admin, :confirmed, organization:) }

  before { host! organization.host }

  it "lists meetings across spaces in the current organization and links to the appropriate registration page" do
    sign_in admin
    approval_component = create(:meeting_component, :published, organization:, settings: { require_registration_approval: true, registration_code_enabled: false })
    attendance_component = create(:meeting_component, :published, organization:, settings: { registration_code_enabled: true })
    settings_component = create(:meeting_component, :published, organization:, settings: { registration_code_enabled: false })
    approval = create_meeting("Approval meeting", approval_component)
    attendance = create_meeting("Attendance meeting", attendance_component)
    settings = create_meeting("Registration settings meeting", settings_component)
    create_list(:registration, 2, meeting: approval)
    create(:registration, meeting: approval, approval_status: :confirmed)
    create(:registration, meeting: approval, approval_status: :declined)
    create(:meeting, component: approval_component, title: { en: "No registrations" }, registrations_enabled: false)
    create_meeting("Participant meeting", approval_component, author: create(:user, :confirmed, organization:))
    create_meeting("Meeting in another organization", create(:meeting_component, :published))

    get "/en/admin/content_review"
    tab = Capybara.string(response.body).find_link("Meetings (3)")
    get tab[:href]

    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_css(".tab-x-container .is-active a", exact_text: "Meetings (3)")
    expect(page).to have_css("tbody tr", count: 3)
    expect(page).to have_no_text("Meeting in another organization")
    expect(page).to have_no_text("No registrations")
    expect(page).to have_no_text("Participant meeting")
    expect(page.find("tr#meeting_#{approval.id}")).to have_css("td", exact_text: "2")

    expect(page).to have_link("Manage registrations", href: admin_meeting_path(approval, "registrations/approval"))
    expect(page).to have_link("Manage registrations", href: admin_meeting_path(attendance, "registrations_attendees"))
    expect(page).to have_link("Manage registrations", href: admin_meeting_path(settings, "registrations/edit"))

    get admin_meeting_path(approval, "registrations/approval")
    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_css("h1", exact_text: "Review registrations")
  end

  it "shows a zero count and an empty state" do
    sign_in admin

    get "/en/admin/content_review/meetings"

    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_link("Meetings (0)")
    expect(response.body).to include("No meetings with registrations enabled.")
  end

  it "denies access to participants" do
    sign_in create(:user, :confirmed, organization:)

    get "/en/admin/content_review/meetings"

    expect(response).to have_http_status(:redirect)
  end

  def create_meeting(title, component, **attributes)
    create(:meeting, :published, :online, :with_registrations_enabled, component:, title: { en: title }, **attributes)
  end

  def admin_meeting_path(meeting, registrations_path)
    component = meeting.component
    "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}/manage/meetings/#{meeting.id}/#{registrations_path}"
  end
end
