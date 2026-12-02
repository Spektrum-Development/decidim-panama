# frozen_string_literal: true

require "rails_helper"
require "decidim/surveys/test/factories"

RSpec.describe "Account landing" do
  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:password) { "dqCFgjfDbC7dPbrv" }
  let(:user) { create(:user, :confirmed, organization:, password:) }
  let(:after_login_path) { "/processes?tab=active#top" }
  let(:survey_id) { nil }

  before do
    host! organization.host
    Decidim::DecidimAwesome::AwesomeConfig.create!(organization:, var: :hashcash_login, value: false)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("AFTER_LOGIN_PATH").and_return(after_login_path)
    allow(ENV).to receive(:[]).with("ONBOARDING_SURVEY_ID").and_return(survey_id)
  end

  def sign_in(redirect_url: nil)
    post "/es/users/sign_in", params: { user: { email: user.email, password: }, redirect_url: }
  end

  it "adds the current locale and preserves the query and fragment" do
    sign_in

    expect(response).to redirect_to("/es/processes?tab=active#top")
  end

  it "renders the homepage for a guest without a stored return path" do
    get "/en"

    expect(response).to have_http_status(:ok)
  end

  context "with a configured locale prefix" do
    let(:after_login_path) { "/en/processes" }

    it "uses the configured locale" do
      sign_in

      expect(response).to redirect_to("/en/processes")
    end
  end

  context "without a configured landing" do
    let(:after_login_path) { nil }

    it "uses Decidim's default landing" do
      sign_in

      expect(response).to redirect_to("/es")
    end
  end

  context "with a landing outside the site" do
    let(:after_login_path) { "//example.org" }

    it "uses Decidim's default landing" do
      sign_in

      expect(response).to redirect_to("/es")
    end
  end

  context "with an onboarding survey" do
    let(:after_login_path) { "/processes" }
    let(:process) { create(:participatory_process, :published, :with_steps, organization:) }
    let(:component) { create(:surveys_component, :published, participatory_space: process) }
    let(:survey) { create(:survey, :published, :allow_responses, component:) }
    let(:survey_id) { survey.id.to_s }
    let(:survey_path) { Decidim::EngineRouter.main_proxy(component).survey_path(survey, locale: :es) }

    it "offers the survey and links to the localized landing when skipped" do
      sign_in

      expect(response).to redirect_to(survey_path)

      follow_redirect!

      expect(Capybara.string(response.body)).to have_link("Omitir encuesta", href: "/es/processes")
    end

    it "honors a saved return destination first" do
      sign_in(redirect_url: "/es/account")

      expect(response).to redirect_to("/es/account")
    end

    it "offers the survey again after signing out from the public landing page" do
      sign_in
      get "/es/processes"
      delete "/es/users/sign_out", headers: { "HTTP_REFERER" => "http://#{organization.host}/es/processes" }
      follow_redirect!
      get "/es/users/sign_in"

      sign_in

      expect(response).to redirect_to(survey_path)
    end

    it "returns to a protected page that prompted sign-in" do
      get "/es/account"
      follow_redirect!

      sign_in

      expect(response).to redirect_to("/es/account")
    end

    it "uses the configured landing when the participant already answered" do
      questionnaire = survey.questionnaire
      create(:response, user:, questionnaire:, question: questionnaire.questions.first)

      sign_in

      expect(response).to redirect_to("/es/processes")
    end

    it "uses the configured landing when the survey is closed" do
      survey.update!(allow_responses: false)

      sign_in

      expect(response).to redirect_to("/es/processes")
    end
  end
end
