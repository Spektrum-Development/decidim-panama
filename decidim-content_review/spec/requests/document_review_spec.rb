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
    not_reviewed = page.find("#{document_selector} .label", exact_text: "Document under review", normalize_ws: true)
    expect(not_reviewed).to have_css('svg[aria-hidden="true"] use[href$="#ri-alert-line"]', visible: :all)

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

    get "/en/admin/logs"
    expect(response.body).to include("marked", "as Reviewed", "as Fact checked")
    expect(Decidim::ActionLog.where(resource: document, user: reviewer, action: %w(mark_document_reviewed mark_document_fact_checked)).count).to eq(2)

    sign_out reviewer
    get public_path
    page = Capybara.string(response.body)
    reviewed = page.find("#{document_selector} .label", exact_text: "Reviewed", normalize_ws: true)
    fact_checked = page.find("#{document_selector} .label", exact_text: "Fact checked", normalize_ws: true)
    expect(reviewed).to have_css('svg[aria-hidden="true"] use[href$="#ri-checkbox-circle-line"]', visible: :all)
    expect(fact_checked).to have_css('svg[aria-hidden="true"] use[href$="#ri-draft-line"]', visible: :all)
    expect(page).to have_no_css("#{document_selector} .label", exact_text: "Document under review", normalize_ws: true)
    download = page.find("#{document_selector} a[href]")
    get URI.parse(download[:href]).request_uri
    expect(response).to have_http_status(:ok)

    sign_in reviewer
    patch "#{admin_path}/#{document.id}", params: { document: { reviewed: "0", fact_checked: "0" } }
    expect(response).to have_http_status(:see_other)
    expect(document.reload).not_to be_content_review_reviewed
    expect(document).not_to be_content_review_fact_checked
    expect(Decidim::ActionLog.where(resource: document, user: reviewer, action: %w(clear_document_reviewed clear_document_fact_checked)).count).to eq(2)
  end

  it "filters documents by review status and preserves the selection after saving" do
    reviewed = create(:attachment, :with_pdf, attached_to: proposal, content_review_reviewed: true)
    fact_checked = create(:attachment, :with_pdf, attached_to: proposal, content_review_fact_checked: true)
    both = create(:attachment, :with_pdf, attached_to: proposal, content_review_reviewed: true, content_review_fact_checked: true)

    sign_in reviewer
    get admin_path
    page = Capybara.string(response.body)
    expect(page).to have_select("Review status", options: ["Show all", "Hide reviewed", "Hide fact checked", "Hide reviewed or fact checked", "Hide reviewed and fact checked"], selected: "Hide reviewed and fact checked")
    expect(page).to have_link("Documents (1)")
    expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(both)}")
    expect(page).to have_css("tbody tr", count: 3)

    get admin_path, params: { status_filter: "hide_reviewed_or_fact_checked" }
    page = Capybara.string(response.body)
    expect(page).to have_select("Review status", selected: "Hide reviewed or fact checked")
    expect(page).to have_css("tbody tr", count: 1)

    get admin_path, params: { status_filter: "hide_fact_checked" }
    page = Capybara.string(response.body)
    expect(page).to have_select("Review status", selected: "Hide fact checked")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(reviewed)}")
    expect(page).to have_css("tbody tr", count: 2)

    get admin_path, params: { status_filter: "hide_reviewed" }
    page = Capybara.string(response.body)
    expect(page).to have_select("Review status", selected: "Hide reviewed")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(fact_checked)}")
    expect(page).to have_css("tbody tr", count: 2)

    get admin_path, params: { status_filter: "show_all", q: "Budget appendix" }
    page = Capybara.string(response.body)
    expect(page).to have_css("tbody tr", count: 1)
    form = page.find("tbody form")
    patch form[:action], params: { document: { reviewed: "1", fact_checked: "0" } }
    follow_redirect!
    page = Capybara.string(response.body)
    expect(page).to have_select("Review status", selected: "Show all")
    expect(page).to have_link("Documents (0)")
    expect(page).to have_field("q", with: "Budget appendix")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(document)}")

    get admin_path, params: { status_filter: "show_all" }
    page = Capybara.string(response.body)
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(both)}")
    expect(page).to have_css("tbody tr", count: 4)
  end

  it "excludes documents from other organizations and prevents updating them" do
    other_document = create(:attachment, :with_pdf, attached_to: create(:proposal), title: { en: "Another organization’s budget" })

    sign_in reviewer
    get admin_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Another organization’s budget")

    patch "#{admin_path}/#{other_document.id}", params: { document: { reviewed: "1", fact_checked: "1" } }
    expect(response).to have_http_status(:not_found)
    expect(other_document.reload).not_to be_content_review_reviewed
  end

  it "counts photos, excludes official and meeting uploads, and shows badges on participant photos" do
    photo = create(:attachment, :with_image, attached_to: proposal, title: { en: "Participant photo" })
    official = create(:proposal, :official, component:)
    official_upload = create(:attachment, :with_pdf, attached_to: official, title: { en: "Official document" })
    meeting_upload = create(:attachment, :with_pdf, attached_to: create(:proposal, :official_meeting, component:))
    process_upload = create(:attachment, :with_pdf, attached_to: process)

    sign_in reviewer
    get admin_path
    page = Capybara.string(response.body)
    expect(page).to have_link("Documents (2)")
    expect(page).to have_text("Participant photo")
    [official_upload, meeting_upload, process_upload].each do |upload|
      expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(upload)}")
    end

    patch "#{admin_path}/#{official_upload.id}", params: { document: { reviewed: "1", fact_checked: "1" } }
    expect(response).to have_http_status(:not_found)

    patch "#{admin_path}/#{photo.id}", params: { document: { reviewed: "1", fact_checked: "0" } }
    expect(response).to have_http_status(:see_other)
    sign_out reviewer
    get public_path
    page = Capybara.string(response.body)
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(photo)} .label", exact_text: "Reviewed", normalize_ws: true, visible: :all)

    get public_path.sub(%r{/\d+\z}, "/#{official.id}")
    page = Capybara.string(response.body)
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(official_upload)} a[href]")
    expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(official_upload)} .label")
  end

  it "keeps the previous status if the audit entry cannot be saved" do
    allow(Decidim::ActionLogger).to receive(:log).with("mark_document_reviewed", reviewer, document, nil).and_raise(ActiveRecord::RecordInvalid)
    sign_in reviewer
    patch "#{admin_path}/#{document.id}", params: { document: { reviewed: "1", fact_checked: "0" } }
    expect(response).to have_http_status(:see_other)
    follow_redirect!
    expect(response.body).to include("Document review statuses could not be saved.")
    expect(document.reload).not_to be_content_review_reviewed
  end

  it "denies review updates from participants" do
    sign_in create(:user, :confirmed, organization:)
    patch "#{admin_path}/#{document.id}", params: { document: { reviewed: "1", fact_checked: "1" } }
    expect(response).to have_http_status(:redirect)
    expect(document.reload).not_to be_content_review_reviewed
  end
end
