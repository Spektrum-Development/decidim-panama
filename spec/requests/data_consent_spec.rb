# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Cookie consent" do
  let(:organization) { create(:organization, available_locales: %w(en es), default_locale: "en") }
  let(:document) { Nokogiri::HTML(response.body) }
  let(:rows) do
    document.css("#dc-modal .cookies__category[data-id='essential'] tbody tr").map do |row|
      name, service, _expiration, description = row.css("td")
      [name.text.strip, service.children.first.text.strip, description.text.strip]
    end
  end

  before do
    host! organization.host
    get decidim.root_path(locale:)
  end

  context "when the locale is English" do
    let(:locale) { "en" }

    it "offers only the essential category" do
      expect(response).to have_http_status(:ok)
      expect(document.css("#dc-modal .cookies__category").map { |category| category["data-id"] }).to eq(["essential"])
    end

    it "lists the platform cookies with their texts" do
      expect(rows.map(&:first)).to eq(["_session_id", Decidim.consent_cookie_name, "dbc_lang", "dbc_signed_in", "pwaInstallPromptSeen"])
      expect(rows).to include(
        ["dbc_lang", "This website", "Remembers the language you chose, for one year. Set only when you choose a language."],
        ["dbc_signed_in", "This website", "Says only that you are signed in, so pages made for you are never served from a stored copy. Removed when you sign out."]
      )
    end
  end

  context "when the locale is Spanish" do
    let(:locale) { "es" }

    it "lists the platform cookies with their texts" do
      expect(rows).to include(
        ["dbc_lang", "Esta página web", "Recuerda el idioma que usted eligió, durante un año. Solo se crea si usted elige un idioma."],
        ["dbc_signed_in", "Esta página web", "Indica solo que usted ha iniciado sesión, para que las páginas hechas para usted nunca se sirvan desde una copia guardada. Se elimina al cerrar la sesión."]
      )
    end
  end
end
