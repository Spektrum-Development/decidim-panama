# frozen_string_literal: true

require "rails_helper"

describe "Decidim email links" do
  let(:organization) { create(:organization, default_locale: "en", name: { en: "Test Organization" }) }
  let(:user) { create(:user, :confirmed, organization:, locale: "en") }
  let(:newsletter) { create(:newsletter, :sent, organization:, subject: { en: "Test newsletter" }, body: { en: "Newsletter body content" }) }
  let(:document) { Nokogiri::HTML(mail.body.decoded) }
  let(:links) { document.css("a").pluck("href") }

  # The production setting; other environments build http links.
  around do |example|
    original = ActionMailer::Base.default_url_options
    ActionMailer::Base.default_url_options = { protocol: "https" }
    example.run
  ensure
    ActionMailer::Base.default_url_options = original
  end

  it "is set in production" do
    production_config = Rails.root.join("config/environments/production.rb").read

    expect(production_config).to include('config.action_mailer.default_url_options = { protocol: "https" }')
  end

  shared_examples "an email with https links" do
    it "builds every link with https and the organization host" do
      expect(links).to be_present
      expect(links).to all(start_with("https://#{organization.host}/"))
    end
  end

  context "with a standard email" do
    let(:mail) { Decidim::UserUpdateMailer.notify(user, %w(field1 field2 field3)) }

    it_behaves_like "an email with https links"

    it "uses https for the header logo link and the footer Help link" do
      expect(document.at_css("td.decidim-bar a")["href"]).to start_with("https://#{organization.host}/")
      expect(document.css("a").find { |link| link.text == "Help" }["href"]).to eq("https://#{organization.host}/en/pages/help")
    end
  end

  context "with a password reset email" do
    let(:mail) { Decidim::DecidimDeviseMailer.reset_password_instructions(user, "token") }

    it_behaves_like "an email with https links"
  end

  context "with a newsletter" do
    let(:mail) { Decidim::NewsletterMailer.newsletter(user, newsletter) }

    it_behaves_like "an email with https links"
  end
end
