# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Document review filter" do
  let(:organization) { create(:organization, default_locale: "en") }
  let(:reviewer) { create(:user, :admin, :confirmed, organization:) }
  let(:component) { create(:proposal_component, participatory_space: create(:participatory_process, organization:)) }
  let(:proposal) { create(:proposal, component:) }

  it "applies the selected review status and includes the current search text" do
    create(:attachment, :with_pdf, attached_to: proposal, title: { en: "Budget appendix" }, content_review_reviewed: true, content_review_fact_checked: true)
    create(:attachment, :with_pdf, attached_to: proposal, title: { en: "Meeting minutes" })

    switch_to_host(organization.host)
    login_as reviewer, scope: :user
    visit "/en/admin/content_review/documents"

    expect(page).to have_no_link("Budget appendix")
    fill_in "q", with: "Budget"
    select "Show all", from: "Review status"

    expect(page).to have_link("Budget appendix")
    expect(page).to have_no_link("Meeting minutes")
    expect(page).to have_select("Review status", selected: "Show all")
  end
end
