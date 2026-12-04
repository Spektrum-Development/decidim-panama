# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Document review" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en") }
  let(:reviewer) { create(:user, :admin, :confirmed, organization:) }
  let(:process) { create(:participatory_process, :published, organization:) }
  let(:component) { create(:proposal_component, :published, participatory_space: process) }
  let(:proposal) { create(:proposal, component:) }
  let!(:document) { create(:attachment, :with_pdf, attached_to: proposal, title: { en: "Budget appendix" }) }
  let(:admin_path) { "/en/admin/content_review/documents" }
  let(:public_path) { "/en/processes/#{process.slug}/f/#{component.id}/proposals/#{proposal.id}" }

  before { host! organization.host }

  it "finds a document, adds and removes both statuses, and keeps its public link available" do
    unfiltered_document = create(:attachment, :with_pdf, attached_to: proposal, title: { en: "Meeting minutes" })
    document_selector = "##{ActionView::RecordIdentifier.dom_id(document)}"
    get public_path
    page = Capybara.string(response.body)
    expect(page).to have_css("#{document_selector} a[href]")
    not_reviewed = page.find("#{document_selector} .label", exact_text: "Not reviewed", normalize_ws: true)
    expect(not_reviewed).to have_css('svg[aria-hidden="true"] use[href$="#ri-question-line"]', visible: :all)

    sign_in reviewer
    get admin_path, params: { q: "Budget appendix" }
    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_css(".tab-x-container .is-active a", exact_text: "Documents (2)")
    expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(unfiltered_document)}")
    row = page.find(document_selector)
    expect(row).to have_link(proposal.title.fetch("en"), href: %r{proposals/#{proposal.id}\z})
    form = row.find("form")
    patch form[:action], params: { document: { reviewed: "1", fact_checked: "1" } }
    expect(response).to have_http_status(:see_other)

    sign_out reviewer
    get public_path
    page = Capybara.string(response.body)
    reviewed = page.find("#{document_selector} .label", exact_text: "Reviewed", normalize_ws: true)
    fact_checked = page.find("#{document_selector} .label", exact_text: "Fact checked", normalize_ws: true)
    expect(reviewed).to have_css('svg[aria-hidden="true"] use[href$="#ri-checkbox-circle-line"]', visible: :all)
    expect(fact_checked).to have_css('svg[aria-hidden="true"] use[href$="#ri-shield-check-line"]', visible: :all)
    expect(page).to have_no_css("#{document_selector} .label", exact_text: "Not reviewed", normalize_ws: true)
    download = page.find("#{document_selector} a[href]")
    get URI.parse(download[:href]).request_uri
    expect(response).to have_http_status(:ok)

    sign_in reviewer
    patch "#{admin_path}/#{document.id}", params: { document: { reviewed: "0", fact_checked: "0" } }
    expect(response).to have_http_status(:see_other)
    expect(document.reload).not_to be_content_review_reviewed
    expect(document).not_to be_content_review_fact_checked
  end

  it "excludes documents from other organizations and prevents updating them" do
    other_document = create(:attachment, :with_pdf, title: { en: "Another organization’s budget" })

    sign_in reviewer
    get admin_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Another organization’s budget")

    patch "#{admin_path}/#{other_document.id}", params: { document: { reviewed: "1", fact_checked: "1" } }
    expect(response).to have_http_status(:not_found)
    expect(other_document.reload).not_to be_content_review_reviewed
  end

  it "denies review updates from participants" do
    sign_in create(:user, :confirmed, organization:)
    patch "#{admin_path}/#{document.id}", params: { document: { reviewed: "1", fact_checked: "1" } }
    expect(response).to have_http_status(:redirect)
    expect(document.reload).not_to be_content_review_reviewed
  end
end
