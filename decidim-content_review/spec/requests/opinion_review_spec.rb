# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"
require "decidim/templates/test/factories"

RSpec.describe "Opinion review" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:reviewer) { create(:user, :admin, :confirmed, organization:) }
  let(:author) { create(:user, :confirmed, organization:) }
  let(:process) { create(:participatory_process, :published, :with_steps, organization:) }
  let(:immediate) { false }
  let(:component) do
    create(:proposal_component, :published, participatory_space: process,
                                            settings: { hold_participant_proposals_until_state_assigned: true, proposal_answering_enabled: true },
                                            step_settings: { process.active_step.id => { publish_answers_immediately: immediate, proposal_answering_enabled: true } })
  end
  let(:root) { create(:taxonomy, organization:, name: { en: "Kind of submission" }) }
  let(:opinion) { create(:taxonomy, organization:, parent: root, name: { en: "Opinion" }) }
  let(:experience) { create(:taxonomy, organization:, parent: root, name: { en: "Personal experience" }) }
  let!(:claim) { create(:taxonomy, organization:, parent: root, name: { en: "Factual claim" }) }
  let(:state) { create(:proposal_state, component:, token: "reviewed") }
  let!(:template) do
    create(:template, organization:, templatable: component, target: :proposal_answer, name: { en: "Reviewed" },
                      description: { en: "Thank you", es: "Gracias" }, field_values: { "proposal_state_id" => state.id })
  end
  let(:dashboard) { "/en/admin/content_review" }
  let(:page) { Capybara.string(response.body) }

  before do
    host! organization.host
    sign_in reviewer
  end

  def submit(*kinds)
    create(:proposal, :unpublished, component:, users: [author], taxonomies: kinds).tap do |proposal|
      Decidim::ActionLogger.log(Decidim::ContentReview::ProposalReview::SUBMISSION_ACTION, author, proposal, nil)
    end
  end

  it "uses configured names for filtering, referral and publication, with fact-checking taking priority" do
    custom_root = create(:taxonomy, organization:, name: { en: "Contribution type" })
    feedback = create(:taxonomy, organization:, parent: custom_root, name: { en: "Feedback" })
    verification = create(:taxonomy, organization:, parent: custom_root, name: { en: "Verify" })
    ready = submit(feedback)
    mixed = submit(feedback)
    submit(opinion)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CONTENT_REVIEW_KIND_TAXONOMY").and_return("Contribution type")
    allow(ENV).to receive(:[]).with("CONTENT_REVIEW_FACT_CHECK_TAXONOMY").and_return("Verify")
    allow(ENV).to receive(:[]).with("CONTENT_REVIEW_QUICK_TAXONOMIES").and_return("Comment, Feedback, Verify")

    post "#{dashboard}/proposals/#{mixed.id}/flag_claim"
    expect(mixed.reload.taxonomies).to contain_exactly(feedback, verification)
    get dashboard, params: { kind: "quick" }
    expect(page).to have_css("tbody tr", count: 1)
    expect(page).to have_css("#review-#{ready.id}")
    post "#{dashboard}/publish", params: { proposal_ids: [mixed.id] }
    expect(mixed.reload).to be_pending_content_review
    post "#{dashboard}/publish", params: { proposal_ids: [ready.id] }
    expect(ready.reload).to be_published
  end

  it "keeps the default taxonomy names when settings are blank" do
    proposal = submit(opinion)
    allow(ENV).to receive(:[]).and_call_original
    %w(CONTENT_REVIEW_KIND_TAXONOMY CONTENT_REVIEW_FACT_CHECK_TAXONOMY CONTENT_REVIEW_QUICK_TAXONOMIES).each do |key|
      allow(ENV).to receive(:[]).with(key).and_return(" ")
    end
    get dashboard, params: { kind: "quick" }
    expect(page).to have_css("#review-#{proposal.id}")
    post "#{dashboard}/proposals/#{proposal.id}/flag_claim"
    expect(proposal.reload.taxonomies).to include(claim)
  end

  it "filters out mixed claims, previews the text and publishes only the selected items" do
    first = submit(opinion)
    second = submit(experience)
    mixed = submit(opinion, claim)
    other = submit(opinion)
    get dashboard, params: { kind: "quick" }
    expect(page).to have_css("tbody tr", count: 3)
    expect(page).to have_css("#review-#{first.id}")
    expect(page).to have_css("details")
    expect(page).to have_text("Proposals (4)")

    post "#{dashboard}/publish", params: { proposal_ids: [first.id, second.id], kind: "quick" }
    expect(response).to redirect_to("#{dashboard}/?kind=quick")
    [first, second].each do |proposal|
      expect(proposal.reload).to be_published
      expect(proposal.state).to eq("reviewed")
      expect(proposal.answer["es"]).to include("Gracias")
    end
    expect(mixed.reload).to be_pending_content_review
    expect(other.reload).to be_pending_content_review
  end

  it "retains the original kind when referring an opinion and rejects a stale selection" do
    proposal = submit(opinion)
    other = submit(experience)
    post "#{dashboard}/proposals/#{proposal.id}/flag_claim"
    expect(proposal.reload.taxonomies).to contain_exactly(opinion, claim)
    get dashboard, params: { kind: claim.id }
    expect(page).to have_css("tbody tr", count: 1)
    expect(page).to have_no_css("#review-#{proposal.id}")
    post "#{dashboard}/publish", params: { proposal_ids: [other.id, proposal.id] }
    expect(flash[:alert]).to be_present
    expect(other.reload).to be_pending_content_review
    expect(proposal.reload).to be_pending_content_review
  end

  it "rejects attachments, existing drafts, unclassified proposals and foreign submissions" do
    document = submit(opinion)
    create(:attachment, :with_pdf, attached_to: document)
    draft = submit(experience)
    draft.update!(answer: { en: "Work in progress" })
    foreign = create(:proposal, :unpublished)
    Decidim::ActionLogger.log(Decidim::ContentReview::ProposalReview::SUBMISSION_ACTION, foreign.creator_author, foreign, nil)
    [document, draft, submit, foreign].each do |proposal|
      post "#{dashboard}/publish", params: { proposal_ids: [proposal.id] }
      expect(flash[:alert]).to be_present
      expect(proposal.reload).not_to be_published
    end
    post "#{dashboard}/proposals/#{foreign.id}/flag_claim"
    expect(response).to have_http_status(:not_found)
  end

  it "explains the disabled bulk action when the taxonomy is missing" do
    root.update!(name: { en: "Other" })
    submit
    get dashboard
    expect(page).to have_button("Publish selected as Reviewed", disabled: true)
    expect(page).to have_text("Set up the Kind of submission taxonomy")
  end

  it "requires the component's Reviewed template and its configured translations" do
    proposal = submit(opinion)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CONTENT_REVIEW_REQUIRED_ANSWER_LOCALES").and_return("en,es")
    template.update!(description: { en: "Incomplete" })
    post "#{dashboard}/publish", params: { proposal_ids: [proposal.id] }
    expect(flash[:alert]).to be_present
    expect(proposal.reload).not_to be_answered

    template.destroy!
    get dashboard
    expect(page).to have_no_css("#review-#{proposal.id}")
    expect(page).to have_button("Publish selected as Reviewed", disabled: true)
    expect(page).to have_text("No eligible submissions on this page")
    post "#{dashboard}/publish", params: { proposal_ids: [proposal.id] }
    expect(proposal.reload).to be_pending_content_review
  end

  it "keeps held previews in the admin area" do
    proposal = submit(opinion)
    path = "/en/admin/participatory_processes/#{process.slug}/components/#{component.id}/manage/proposals"
    get path
    expect(page).to have_link("Preview", href: "#{path}/#{proposal.id}", visible: :all)
    get "/en/processes/#{process.slug}/f/#{component.id}/proposals/#{proposal.id}"
    expect(response).to have_http_status(:not_found)
  end

  it "denies participants both actions" do
    proposal = submit(opinion)
    sign_in author
    post "#{dashboard}/publish", params: { proposal_ids: [proposal.id] }
    post "#{dashboard}/proposals/#{proposal.id}/flag_claim"
    expect(proposal.reload).to be_pending_content_review
    expect(proposal.taxonomies).to contain_exactly(opinion)
  end

  context "with immediate publication" do
    let(:immediate) { true }

    it "publishes the Reviewed answer directly" do
      proposal = submit(experience)
      post "#{dashboard}/publish", params: { proposal_ids: [proposal.id] }
      expect(proposal.reload).to be_published
      expect(proposal).to be_published_state
    end
  end
end
