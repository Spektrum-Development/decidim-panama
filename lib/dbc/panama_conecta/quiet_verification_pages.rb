# frozen_string_literal: true

module Dbc
  module PanamaConecta
    class QuietVerificationPages
      AUTHORIZATIONS_PATH = %r{\A/(?:[a-z]{2}(?:-[a-zA-Z]{2})?/)?authorizations(?:/|\z)}
      OMNIAUTH_PATH = %r{\A/users/auth/panama_conecta(?:/|\z)}
      OMNIAUTH_REGISTRATION_PATH = %r{\A/(?:[a-z]{2}(?:-[a-zA-Z]{2})?/)?omniauth_registrations(?:[/.]|\z)}

      def initialize(app)
        @app = app
      end

      def call(env)
        return @app.call(env) unless quiet_request?(env)

        Rails.logger.silence(Logger::ERROR) { @app.call(env) }
      end

      private

      def quiet_request?(env)
        path = env["PATH_INFO"].to_s
        return true if path.match?(AUTHORIZATIONS_PATH) || path.match?(OMNIAUTH_PATH) || path.match?(OMNIAUTH_REGISTRATION_PATH)
        return false unless path == "/users/auth/failure"

        Rack::Utils.parse_query(env["QUERY_STRING"].to_s)["strategy"] == "panama_conecta"
      end
    end
  end
end
