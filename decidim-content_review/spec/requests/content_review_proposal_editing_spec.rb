# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Editing a proposal after its check" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:author) { create(:user, :confirmed, organization:) }
  let(:reviewer) { create(:user, :admin, :confirmed, organization:) }
  let(:hold) { false }
  let(:process) { create(:participatory_process, :published, :with_steps, organization:) }
  let(:component) do
    create(:proposal_component, :published, participatory_space: process,
                                            settings: { hold_participant_proposals_until_state_assigned: hold, attachments_allowed: true },
                                            step_settings: { process.active_step.id => { publish_answers_immediately: false, creation_enabled: true } })
  end
  let(:proposal) { create(:proposal, component:, users: [author]) }
  let(:proposal_path) { "/processes/#{process.slug}/f/#{component.id}/proposals/#{proposal.id}" }
  let(:admin_path) { "/en/admin/participatory_processes/#{process.slug}/components/#{component.id}/manage/proposals/#{proposal.id}" }
  let(:changes) { { proposal: { title: "A title changed by the author", body: "A body changed by the author after the check" } } }
  let(:messages) do
    {
      "en" => "This proposal is under review or already reviewed, so it can no longer be edited.",
      "es" => "Esta propuesta está en revisión o ya fue revisada, por lo que no se puede editar."
    }
  end

  before { host! organization.host }

  def answer_proposal(internal_state)
    sign_in reviewer
    get admin_path
    answer_form = Capybara.string(response.body).find("form.edit_proposal_answer")
    patch answer_form[:action], params: { proposal_answer: { internal_state:, answer: { en: "Reviewed", es: "Revisado" } } }
    expect(flash[:notice]).to be_present
  end

  def review_attachment(*traits)
    attachment = create(:attachment, *traits, attached_to: proposal)
    sign_in reviewer
    patch "/en/admin/content_review/documents/#{attachment.id}", params: { document: { reviewed: "1", fact_checked: "0" } }
    expect(attachment.reload).to be_content_review_reviewed
  end

  def expect_edit_link(visible:)
    get "/en#{proposal_path}"
    expect(response).to have_http_status(:ok)
    expect(response.body.include?("#{proposal_path}/edit")).to be(visible)
  end

  shared_examples "a locked proposal" do |edit: "edit", update: "", back: ""|
    it "refuses the author's changes with a message in the language of the page" do
      expect(proposal.reload).not_to be_editable_by(author)
      sign_in author

      messages.each do |locale, message|
        get "/#{locale}#{proposal_path}/#{edit}"
        expect(response).to redirect_to("/#{locale}#{proposal_path}#{back}")
        expect(flash[:alert]).to eq(message)

        expect { patch "/#{locale}#{proposal_path}#{update}", params: changes }.not_to(change { proposal.reload.attributes })
        expect(response).to redirect_to("/#{locale}#{proposal_path}#{back}")
        expect(flash[:alert]).to eq(message)
      end
    end
  end

  it "lets the author edit a proposal that has not been checked" do
    create(:attachment, :with_pdf, attached_to: proposal)
    sign_in author
    expect_edit_link(visible: true)

    get "/en#{proposal_path}/edit"
    expect(response).to have_http_status(:ok)

    patch "/en#{proposal_path}", params: changes
    expect(proposal.reload.title["en"]).to eq("A title changed by the author")
  end

  it "lets the author edit a draft with a reviewed document" do
    proposal.update!(published_at: nil)
    review_attachment(:with_pdf)
    sign_in author

    get "/en#{proposal_path}/edit_draft"
    expect(response).to have_http_status(:ok)
  end

  it "does not give the reason to other participants" do
    answer_proposal("evaluating")
    sign_in create(:user, :confirmed, organization:)
    get "/en#{proposal_path}/edit"

    expect(flash[:alert]).to eq("You are not authorized to perform this action.")
  end

  context "when a state is assigned and its answer is not published" do
    before { answer_proposal("evaluating") }

    it_behaves_like "a locked proposal"

    it "hides the edit link" do
      sign_in author
      expect_edit_link(visible: false)
    end

    it "opens again when the state is removed" do
      answer_proposal("not_answered")
      sign_in author
      expect_edit_link(visible: true)
    end
  end

  context "when a document is reviewed" do
    before { review_attachment(:with_pdf) }

    it_behaves_like "a locked proposal"

    it "does not let the author replace the document" do
      file = ActiveStorage::Blob.create_and_upload!(io: File.open(Decidim::Dev.asset("city.jpeg")), filename: "city.jpeg", content_type: "image/jpeg").signed_id
      sign_in author
      replacement = changes[:proposal].merge(attachments: [], add_attachments: [{ title: "Another file", file: }])

      expect { patch "/en#{proposal_path}", params: { proposal: replacement } }.not_to(change { proposal.reload.attachments.ids })
    end

    it "hides the edit link" do
      sign_in author
      expect_edit_link(visible: false)
    end
  end

  context "when an image is reviewed" do
    before { review_attachment(:with_image) }

    it_behaves_like "a locked proposal"
  end

  context "when the proposal is held for review" do
    let(:hold) { true }
    let(:proposal) { create(:proposal, :unpublished, component:, users: [author]) }

    before do
      sign_in author
      post "/en#{proposal_path}/publish"
    end

    it_behaves_like "a locked proposal", edit: "edit_draft", update: "/update_draft", back: "/review"
    it_behaves_like "a locked proposal", back: "/review"

    it "refuses other participants" do
      sign_in create(:user, :confirmed, organization:)
      get "/en#{proposal_path}/edit"

      expect(flash[:alert]).to eq("You are not authorized to perform this action.")
    end

    context "and its answer is removed after the publication" do
      before do
        answer_proposal("accepted")
        post "/en/admin/participatory_processes/#{process.slug}/components/#{component.id}/manage/proposals/publish_answers", params: { proposal_ids: [proposal.id] }
        expect(proposal.reload).to be_published
        answer_proposal("not_answered")
        expect(proposal.reload).not_to be_answered
      end

      it_behaves_like "a locked proposal"
    end
  end
end
