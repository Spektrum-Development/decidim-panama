# frozen_string_literal: true

require "rails_helper"
require "decidim/templates/test/factories"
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

  let(:required_locales) { "en,es" }

  before do
    host! organization.host
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("CONTENT_REVIEW_REQUIRED_ANSWER_LOCALES").and_return(required_locales)
  end

  def submit_proposal
    sign_in author
    post "#{public_collection}/#{proposal.id}/publish"
  end

  def save_answer(answer = { en: "Confirmed", es: "Confirmado" })
    sign_in reviewer
    get "#{admin_collection}/#{proposal.id}"
    answer_form = Capybara.string(response.body).find("form.edit_proposal_answer")
    patch answer_form[:action], params: { proposal_answer: { internal_state: "accepted", answer: } }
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

  it "lists pending submissions across enabled components in the current organization" do
    submit_proposal
    proposal.update!(updated_at: 1.day.ago)
    other_component = create(:proposal_component, participatory_space: process, settings: component.settings.to_h)
    other_submission = create(:proposal, :unpublished, component: other_component, users: [author])
    disabled_component = create(:proposal_component, participatory_space: process)
    disabled_submission = create(:proposal, :unpublished, component: disabled_component, users: [author])
    external_component = create(:proposal_component, settings: component.settings.to_h)
    external_submission = create(:proposal, :unpublished, component: external_component)
    published_submission = create(:proposal, component:, users: [author])
    draft = create(:proposal, :unpublished, component:, users: [author])
    [other_submission, disabled_submission, external_submission, published_submission].each do |submission|
      Decidim::ActionLogger.log(Decidim::ContentReview::ProposalReview::SUBMISSION_ACTION, submission.creator_author, submission, nil)
    end

    sign_in reviewer
    get "/en/admin/content_review"

    expect(response).to have_http_status(:ok)
    page = Capybara.string(response.body)
    expect(page).to have_text("Each proposal becomes public as soon as its answer is published.")
    expect(page).to have_link("Proposals (2)")
    expect(page).to have_css("tbody tr", count: 2)
    row = page.first("tbody tr")
    expect(row).to have_link(Decidim::Proposals::ProposalPresenter.new(proposal).title, href: "#{admin_collection}/#{proposal.id}")
    expect(row).to have_link(component.name["en"], href: admin_collection)
    expect(row).to have_css('button[data-controller="dropdown"][aria-label^="Actions for"]')
    actions = row.find(".dropdown__action", visible: :all)
    expect(actions).to have_link("Answer proposal", href: "#{admin_collection}/#{proposal.id}", visible: :all)
    expect(actions).to have_link("Manage component proposals", href: admin_collection, visible: :all)
    expect(row).to have_css("td", exact_text: author.name)
    expect(row).to have_css("td", exact_text: I18n.l(proposal.reload.updated_at, format: :decidim_short))
    expect(page).to have_link(href: "/en/admin/participatory_processes/#{process.slug}/components/#{other_component.id}/manage/proposals/#{other_submission.id}", visible: :all)
    expect(page).to have_no_link(href: "#{admin_collection}/#{draft.id}", visible: :all)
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

  it "saves incomplete drafts but rejects the entire publication selection" do
    submit_proposal
    save_answer(en: "Confirmed", es: "<p>&nbsp;</p>")
    expect(response).to have_http_status(:redirect)
    ready = create(:proposal, :accepted_not_published, component:, answer: { en: "Yes", es: "Sí" })
    queries = []
    capture = ->(event) { queries << event.payload[:sql] }
    ActiveSupport::Notifications.subscribed(capture, "sql.active_record") do
      post "#{admin_collection}/publish_answers.js", params: { proposal_ids: [ready.id, proposal.id] }
    end

    expect(queries).to include(a_string_matching(/FROM "decidim_proposals_proposals".*ORDER BY .*"id" ASC FOR UPDATE/))

    expect(response.body).to include("No answers were published")
    expect(proposal.reload).to be_pending_content_review
    expect(proposal.answer["en"]).to include("Confirmed")
    expect(ready.reload).not_to be_published_state
  end

  it "preserves an existing public translation when an edit omits it" do
    submit_proposal
    save_answer
    post "#{admin_collection}/publish_answers.js", params: { proposal_ids: [proposal.id] }
    save_answer(en: "Updated")
    expect(response).to have_http_status(:unprocessable_content)
    expect(proposal.reload.answer["es"]).to include("Confirmado")
    expect(proposal).to be_published_state
  end

  context "when answering from a template" do
    let(:proposal) { create(:proposal, component:) }
    let(:template) do
      create(:template, organization:, target: :proposal_answer, templatable: component,
                        description: { en: "Confirmed" }, field_values: { "proposal_state_id" => create(:proposal_state, component:, token: "verified").id })
    end

    before { sign_in reviewer }

    def apply_template
      post "#{admin_collection}/update_multiple_answers", params: { proposal_ids: [proposal.id], template: { template_id: template.id } }
    end

    it "queues an incomplete draft" do
      expect { apply_template }.to have_enqueued_job(Decidim::Proposals::Admin::ProposalAnswerJob)
      expect(flash[:alert]).to be_nil
    end

    context "with a published answer" do
      let(:proposal) { create(:proposal, :accepted, component:) }

      it "reports the affected proposal before queuing an incomplete edit" do
        expect { apply_template }.not_to have_enqueued_job(Decidim::Proposals::Admin::ProposalAnswerJob)
        expect(flash[:alert]).to include("[#{proposal.id}]")
        expect(flash[:notice]).to be_nil
      end
    end

    context "with immediate publication" do
      let(:publish_answers_immediately) { true }

      it "reports an incomplete template without queuing a job or claiming success" do
        expect { apply_template }.not_to have_enqueued_job(Decidim::Proposals::Admin::ProposalAnswerJob)
        expect(flash[:alert]).to include("[#{proposal.id}]")
        expect(flash[:notice]).to be_nil
      end

      it "queues a complete template" do
        template.update!(description: { en: "Confirmed", es: "Confirmado" })
        expect { apply_template }.to have_enqueued_job(Decidim::Proposals::Admin::ProposalAnswerJob)
        expect(flash[:alert]).to be_nil
      end
    end
  end

  it "rechecks publication state when an editor loaded the proposal before bulk publication" do
    submit_proposal
    save_answer
    stale = proposal.reload
    post "#{admin_collection}/publish_answers.js", params: { proposal_ids: [proposal.id] }
    expect(stale).not_to be_published_state

    form = Decidim::Proposals::Admin::ProposalAnswerForm.from_params(internal_state: "accepted", answer: { en: "Edited" })
                                                        .with_context(current_user: reviewer, current_component: component, current_organization: organization)
    Decidim::Proposals::Admin::AnswerProposal.call(form, stale)
    expect(form.errors[:answer_es]).to be_present
    expect(proposal.reload.answer["es"]).to include("Confirmado")
  end

  context "when the required languages setting is unset" do
    let(:required_locales) { nil }

    it "allows bulk publication without answer text" do
      submit_proposal
      save_answer({})
      post "#{admin_collection}/publish_answers.js", params: { proposal_ids: [proposal.id] }
      expect(proposal.reload).to be_published_state
      expect(proposal).to be_published
    end
  end

  context "when the required languages setting is blank" do
    let(:required_locales) { "" }
    let(:publish_answers_immediately) { true }

    it "allows immediate publication without a translation" do
      submit_proposal
      save_answer(en: "Confirmed")
      expect(proposal.reload).to be_published_state
      expect(proposal).to be_published
    end
  end

  context "with a configured list of required languages" do
    let(:required_locales) { "fr, es " }

    it "publishes in bulk with an empty optional language and ignores disabled locales" do
      submit_proposal
      save_answer(es: "Confirmado", en: "")
      post "#{admin_collection}/publish_answers.js", params: { proposal_ids: [proposal.id] }
      expect(proposal.reload).to be_published_state
    end

    context "with immediate publication" do
      let(:publish_answers_immediately) { true }

      it "requires Spanish even when the default language is filled" do
        submit_proposal
        save_answer(en: "Confirmed")
        expect(response).to have_http_status(:unprocessable_content)
        expect(proposal.reload).to be_pending_content_review

        save_answer(es: "Confirmado")
        expect(proposal.reload).to be_published_state
      end

      it "keeps the translation safeguard when no configured language is enabled" do
        organization.update!(available_locales: ["en"])
        submit_proposal
        save_answer(en: "")
        expect(response).to have_http_status(:unprocessable_content)
        expect(proposal.reload).to be_pending_content_review
      end
    end
  end

  context "when answers are published immediately" do
    let(:publish_answers_immediately) { true }

    it "only requires languages enabled for this organization" do
      organization.update!(available_locales: ["en"])
      create(:organization, available_locales: %w(en es))
      submit_proposal
      save_answer(en: "Confirmed")
      expect(proposal.reload).to be_published_state
    end

    it "keeps headings without a translation private" do
      submit_proposal
      save_answer(en: "Confirmed", es: "<h2>Resultado</h2><p><br></p>")
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Enter an answer in es")
      expect(proposal.reload).to be_pending_content_review
      expect(proposal).not_to be_answered
    end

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
