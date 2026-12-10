# frozen_string_literal: true

require "rails_helper"

describe "Decidim email branding" do
  let(:organization) { create(:organization, default_locale: "en", name: { en: "Test Organization" }, logo:) }
  let(:logo) { Decidim::Dev.test_file("city.jpeg", "image/jpeg") }
  let(:user) { create(:user, :confirmed, organization:, locale: "en") }
  let(:newsletter) { create(:newsletter, organization:, subject: { en: "Test newsletter" }, body: { en: "Newsletter body content" }) }
  let(:document) { Nokogiri::HTML(delivered.html_part.body.decoded) }
  let(:header) { document.at_css("td.decidim-bar") }

  # Delivered, so the styles are checked after premailer has inlined them.
  let(:delivered) do
    mail.deliver_now
    ActionMailer::Base.deliveries.last
  end

  shared_examples "a branded email" do
    it "renders the header and the bottom band in the site colour" do
      expect(header["bgcolor"]).to eq("#0E2A2C")
      expect(header.css("th").pluck("bgcolor").uniq).to eq(["#0E2A2C"])
      expect(document.at_css("th.cityhall-bar")["bgcolor"]).to eq("#0E2A2C")
    end

    it "renders the logo at the left of the header, linked to the organization" do
      logo_link = header.at_css("th[align='left'] > a")

      expect(header.css("center")).to be_empty
      expect(header.css("th.columns").size).to eq(1)
      expect(logo_link["href"]).to include(organization.host)
      expect(logo_link.at_css("img")["alt"]).to eq("Test Organization")
    end

    context "when the organization has no logo" do
      let(:logo) { nil }

      it "renders the organization name in white" do
        logo_link = header.at_css("th[align='left'] > a")

        expect(logo_link.text.strip).to eq("Test Organization")
        expect(logo_link["style"]).to include("color: #ffffff")
      end
    end
  end

  context "with a standard email" do
    let(:mail) { Decidim::UserUpdateMailer.notify(user, %w(field1 field2 field3)) }

    it_behaves_like "a branded email"
  end

  %w(basic_only_text image_text_cta).each do |template|
    context "with a newsletter using the #{template} template" do
      let(:mail) { Decidim::NewsletterMailer.newsletter(user, newsletter) }

      before { newsletter.template.update!(manifest_name: template) }

      it_behaves_like "a branded email"
    end
  end
end
