# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Content review publication" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:author) { create(:user, :confirmed, organization:) }
  let(:reviewer) { create(:user, :admin, :confirmed, organization:) }
  let(:hold) { true }
  let(:publish_answers_immediately) { false }
  let(:process) { create(:participatory_process, :published, :with_steps, organization:) }
  let(:component) do
    create(:proposal_component, :published, participatory_space: process,
                                            settings: { hold_participant_proposals_until_state_assigned: hold },
                                            step_settings: { process.active_step.id => { publish_answers_immediately:, creation_enabled: true } })
  end
  let(:proposal) { create(:proposal, :unpublished, component:, users: [author]) }
  let(:public_collection) { "/en/processes/#{process.slug}/f/#{component.id}/proposals" }
  let(:admin_collection) { "/en/admin/participatory_processes/#{process.slug}/components/#{component.id}/manage/proposals" }

  before { host! organization.host }

  def submit_proposal
    sign_in author
    post "#{public_collection}/#{proposal.id}/publish"
  end

  def save_answer
    sign_in reviewer
    get "#{admin_collection}/#{proposal.id}"
    answer_form = Capybara.string(response.body).find("form.edit_proposal_answer")
    patch answer_form[:action], params: { proposal_answer: { internal_state: "accepted" } }
    expect(response).to have_http_status(:redirect)
  end

  it "accepts a submission for review and lets the author start another proposal" do
    submit_proposal

    expect(response).to redirect_to("#{public_collection}/#{proposal.id}/review")
    expect(proposal.reload).to be_pending_content_review
    expect(Decidim::ActionLog.where(resource: proposal, action: "publish")).not_to exist

    follow_redirect!
    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_css("h1", exact_text: "Your proposal was submitted for review")
    expect(page).to have_text("fact-check factual claims")
    expect(page).to have_text("terms of use and code of conduct")
    expect(page).to have_text("without editing it")
    expect(page).to have_text("notify you by email when your proposal is published")
    expect(page).to have_link("Back to proposals", href: public_collection)

    get "#{public_collection}/new"
    expect(response).to have_http_status(:ok)

    sign_out author
    get "#{public_collection}/#{proposal.id}"
    expect(response).to have_http_status(:not_found)
  end

  it "keeps the confirmation page private to the proposal’s authors" do
    submit_proposal
    confirmation_url = response.location

    sign_in create(:user, :confirmed, organization:)
    get confirmation_url

    expect(response).to have_http_status(:not_found)
  end

  it "describes the submission in the admin activity log" do
    submit_proposal
    sign_in reviewer
    get "/en/admin/logs"

    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_css(".logs__log__explanation", text: /submitted the proposal .+ for content review/)
  end

  it "publishes the proposal when staff publish its saved answer" do
    submit_proposal
    save_answer

    expect(proposal.reload).to be_pending_content_review
    expect(proposal).not_to be_published_state

    get admin_collection
    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_text("Pending review")

    post "#{admin_collection}/publish_answers.js", params: { proposal_ids: [proposal.id] }

    expect(response).to have_http_status(:ok)
    expect(proposal.reload).to be_published
    expect(proposal.state).to eq("accepted")

    sign_out reviewer
    get "#{public_collection}/#{proposal.id}"
    expect(response).to have_http_status(:ok)
  end

  context "when answers are published immediately" do
    let(:publish_answers_immediately) { true }

    it "publishes the proposal when staff save its answer" do
      submit_proposal
      save_answer

      expect(proposal.reload).to be_published
      expect(proposal.state).to eq("accepted")
    end
  end

  context "with the hold off" do
    let(:hold) { false }

    it "publishes the participant's proposal immediately" do
      submit_proposal

      expect(proposal.reload).to be_published
    end
  end
end
