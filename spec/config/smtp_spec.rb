# frozen_string_literal: true

require "rails_helper"

RSpec.describe "SMTP configuration" do
  let(:production_config) { Rails.root.join("config/environments/production.rb").read }
  let(:starttls) { nil }
  let(:settings) do
    {
      address: "smtp.example.org",
      enable_starttls: Decidim::Env.new("SMTP_STARTTLS").present?,
      enable_starttls_auto: Decidim::Env.new("SMTP_STARTTLS_AUTO", true).present?
    }
  end
  let(:session) { Mail::SMTP.new(settings).send(:build_smtp_session) }

  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("SMTP_STARTTLS", nil).and_return(starttls)
  end

  it "reads the STARTTLS requirement from SMTP_STARTTLS in production" do
    expect(production_config).to include(':enable_starttls => Decidim::Env.new("SMTP_STARTTLS").present?')
    expect(production_config).to include(':enable_starttls_auto => Decidim::Env.new("SMTP_STARTTLS_AUTO", true).present?')
  end

  it "uses STARTTLS only when the server offers it by default" do
    expect(session).to be_starttls_auto
    expect(session).not_to be_starttls_always
  end

  context "when SMTP_STARTTLS is set" do
    let(:starttls) { "1" }

    it "requires STARTTLS" do
      expect(session).to be_starttls_always
    end
  end

  context "when SMTP_STARTTLS is false" do
    let(:starttls) { "false" }

    it "uses STARTTLS only when the server offers it" do
      expect(session).to be_starttls_auto
      expect(session).not_to be_starttls_always
    end
  end
end
