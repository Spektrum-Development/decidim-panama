# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Bulk publication of reviewed proposals" do
  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:reviewer) { create(:user, :admin, :confirmed, organization:) }
  let(:author) { create(:user, :confirmed, organization:) }
  let(:process) { create(:participatory_process, :published, :with_steps, organization:) }
  let(:component) do
    create(:proposal_component, :published, participatory_space: process,
                                            settings: { hold_participant_proposals_until_state_assigned: true },
                                            step_settings: { process.active_step.id => { publish_answers_immediately: false } })
  end

  it "publishes the selected pending proposals and leaves the unselected proposal in review" do
    proposals = create_list(:proposal, 3, :unpublished, :accepted_not_published, component:, answer: { en: "Reviewed", es: "Revisado" }, users: [author])
    proposals.each do |proposal|
      Decidim::ActionLogger.log(Decidim::ContentReview::ProposalReview::SUBMISSION_ACTION, author, proposal, nil)
    end
    selected = proposals.first(2)
    unselected = proposals.last

    switch_to_host(organization.host)
    login_as reviewer, scope: :user
    visit Decidim::EngineRouter.admin_proxy(component).proposals_path

    selected.each do |proposal|
      find(".js-proposal-id-#{proposal.id}").set(true)
    end
    click_on "Actions"
    click_on "Publish answers"
    click_on(id: "js-submit-publish-answers")

    expect(page).to have_content(I18n.t("decidim.proposals.publish_answers.success"))
    selected.each do |proposal|
      expect(proposal.reload).to be_published
      expect(proposal).to be_published_state
    end
    expect(unselected.reload).to be_pending_content_review
    expect(unselected).not_to be_published_state
  end
end
