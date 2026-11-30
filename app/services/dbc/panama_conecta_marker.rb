# frozen_string_literal: true

require "openssl"

module Dbc
  # A stable, pseudonymous identifier for a Panamá Conecta cédula. The key is derived from
  # Decidim's existing SECRET_KEY_BASE; neither the raw cédula nor the derived key leaves this app.
  module PanamaConectaMarker
    module_function

    def generate(cedula)
      return unless cedula.is_a?(String) && cedula.present?

      normalized = cedula.to_s.strip.upcase.gsub(/\s+/, "")
      return if normalized.empty?

      OpenSSL::HMAC.hexdigest("SHA256", marker_key, normalized)
    end

    def marker_key
      ActiveSupport::KeyGenerator.new(Rails.application.secret_key_base)
                                 .generate_key("dbc-panama-conecta-cedula-marker", 32)
    end
  end
end
