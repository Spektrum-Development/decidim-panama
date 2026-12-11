# frozen_string_literal: true

require "rails_helper"

describe "Images in Decidim emails" do
  let(:organization) { create(:organization, default_locale: "en", logo: Decidim::Dev.test_file("city.jpeg", "image/jpeg")) }
  let(:user) { create(:user, :confirmed, organization:, locale: "en") }
  let(:sources) { Nokogiri::HTML(delivered.html_part.body.decoded).css("img").pluck("src") }
  let(:site) { "http://#{Regexp.escape(organization.host)}(:\\d+)?" }
  let(:logo_address) { %r{\A#{site}/rails/active_storage/representations/redirect/} }
  let(:image_address) { %r{\A#{site}/rails/active_storage/blobs/redirect/} }

  let(:delivered) do
    mail.deliver_now
    ActionMailer::Base.deliveries.last
  end

  # Once the variant exists, Decidim answers with its address in the storage.
  before { organization.attached_uploader(:logo).variant(:medium).processed }

  context "with a standard email" do
    let(:mail) { Decidim::UserUpdateMailer.notify(user, %w(field1 field2 field3)) }

    it "takes the logo through the application" do
      expect(sources).to contain_exactly(match(logo_address))
    end
  end

  context "with a newsletter with a main image" do
    let(:newsletter) { create(:newsletter, :sent, organization:, subject: { en: "Test newsletter" }, body: { en: "Newsletter body content" }) }
    let(:mail) { Decidim::NewsletterMailer.newsletter(user, Decidim::Newsletter.find(newsletter.id)) }

    before do
      newsletter.template.update!(manifest_name: "image_text_cta")
      images = Decidim::ContentBlock.find(newsletter.template.id).images_container
      images.main_image = Decidim::Dev.test_file("city2.jpeg", "image/jpeg")
      images.save
    end

    it "takes the logo and the main image through the application" do
      expect(sources).to contain_exactly(match(logo_address), match(image_address))
    end
  end

  describe "the address of the logo", type: :request do
    before { organization.update!(force_users_to_authenticate_before_access_organization: true) }

    it "redirects to the storage without signing in" do
      host! organization.host
      get organization.attached_uploader(:logo).variant_path(:medium)

      expect(response).to have_http_status(:found)
      expect(response.location).to include("/rails/active_storage/disk/")
    end
  end
end
