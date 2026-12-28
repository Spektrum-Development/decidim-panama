# frozen_string_literal: true

module Decidim
  module ContentReview
    module AnswerTranslations
      def self.enabled?
        ENV["CONTENT_REVIEW_REQUIRED_ANSWER_LOCALES"].present?
      end

      def self.missing_locales(answer, organization)
        translations = answer.to_h.stringify_keys
        required_locales(organization).reject do |locale|
          fragment = Nokogiri::HTML.fragment(translations[locale.to_s].to_s)
          fragment.css("h1,h2,h3,h4,h5,h6,script,style").remove
          fragment.text.delete("\u200B\uFEFF").present?
        end
      end

      def self.required_locales(organization)
        configured = ENV["CONTENT_REVIEW_REQUIRED_ANSWER_LOCALES"].to_s.split(",").map(&:strip)
        available = organization.available_locales
        (available & configured).presence || available
      end
    end
  end
end
