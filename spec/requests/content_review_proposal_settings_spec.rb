# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Content review proposal settings" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:component) { create(:proposal_component, organization:) }
  let(:path) { "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}" }
  let(:checkbox_label) { "Hold participant proposals for review until a state is assigned" }

  before do
    host! organization.host
    sign_in create(:user, :admin, :confirmed, organization:)
  end

  it "shows the checkbox unchecked by default" do
    get "#{path}/edit"

    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_unchecked_field(checkbox_label)
  end

  it "saves the checkbox independently for the component and allows disabling it" do
    other_component = create(:proposal_component, organization:)

    patch path, params: component_settings_params("1")

    expect(response).to have_http_status(:redirect)
    expect(component.reload.settings.hold_participant_proposals_until_state_assigned).to be(true)
    expect(other_component.reload.settings.hold_participant_proposals_until_state_assigned).to be(false)

    patch path, params: component_settings_params("0")

    expect(response).to have_http_status(:redirect)
    expect(component.reload.settings.hold_participant_proposals_until_state_assigned).to be(false)
  end

  def component_settings_params(value)
    {
      component: {
        name: component.name,
        settings: component.settings.to_h.merge(hold_participant_proposals_until_state_assigned: value)
      }
    }
  end
end
