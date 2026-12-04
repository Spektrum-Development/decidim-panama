# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Content review meeting settings" do
  include Devise::Test::IntegrationHelpers

  let(:organization) { create(:organization, default_locale: "en", available_locales: %w(en es)) }
  let(:component) { create(:meeting_component, organization:) }
  let(:path) { "/en/admin/participatory_processes/#{component.participatory_space.slug}/components/#{component.id}" }
  let(:checkbox_label) { "Require approval for meeting registrations" }

  before do
    host! organization.host
    sign_in create(:user, :admin, :confirmed, organization:)
  end

  it "shows the approval setting unchecked by default" do
    get "#{path}/edit"

    expect(response).to have_http_status(:ok)
    expect(Capybara.string(response.body)).to have_unchecked_field(checkbox_label)
  end

  it "enables and disables approval independently for each component" do
    other_component = create(:meeting_component, participatory_space: component.participatory_space)

    patch path, params: component_settings_params("1")

    expect(response).to have_http_status(:redirect)
    expect(component.reload.settings.require_registration_approval).to be(true)
    expect(other_component.reload.settings.require_registration_approval).to be(false)

    patch path, params: component_settings_params("0")

    expect(response).to have_http_status(:redirect)
    expect(component.reload.settings.require_registration_approval).to be(false)
  end

  def component_settings_params(value)
    {
      component: {
        name: component.name,
        settings: component.settings.to_h.merge(require_registration_approval: value)
      }
    }
  end
end
