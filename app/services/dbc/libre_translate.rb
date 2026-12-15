# frozen_string_literal: true

# Decidim's machine translation, pointed at LibreTranslate on the same host (D74). Decidim's worker
# calls it for each translatable field when a contribution is saved, and shows the result as a
# machine translation beside the original. The text goes no further than the host, so it stays in
# the hosting region, and no outside company handles it. Loaded because
# DECIDIM_MACHINE_TRANSLATION_SERVICE names the class; Decidim itself is unchanged.
require "json"
require "net/http"

module Dbc
  class LibreTranslate
    ENDPOINT = URI("#{ENV.fetch("LIBRETRANSLATE_URL", "http://libretranslate:5000")}/translate")

    attr_reader :resource, :field_name, :text, :target_locale, :source_locale

    # The argument order is Decidim's (MachineTranslationFieldsJob)
    def initialize(resource, field_name, text, target_locale, source_locale)
      @resource = resource
      @field_name = field_name
      @text = text
      @target_locale = target_locale
      @source_locale = source_locale
    end

    def translate
      return if text.blank?
      # No machine translation into or out of Ngäbere (D202, D219): LibreTranslate has no Ngäbere,
      # and people translate it
      return if [target_locale, source_locale].map(&:to_s).include?("gym")

      Decidim::MachineTranslationSaveJob.perform_later(resource, field_name, target_locale, translated_text)
    end

    def translated_text
      response = Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: ENDPOINT.scheme == "https", open_timeout: 5, read_timeout: 120) do |http|
        # Rich-text fields arrive as HTML; LibreTranslate keeps the markup when told so
        body = { q: text, source: source_locale.to_s, target: target_locale.to_s, format: "html" }.to_json
        http.post(ENDPOINT.path, body, "Content-Type" => "application/json")
      end
      # Raising lets Sidekiq retry the job. The message names the record, never its text, because
      # the logs leave the region only with identifiers removed (D73)
      raise "LibreTranslate answered #{response.code} for #{resource.class.name} #{resource.id} #{field_name}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body).fetch("translatedText")
    end
  end
end
