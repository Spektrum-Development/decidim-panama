# frozen_string_literal: true

require "omniauth-oauth2"
require "faraday"
require "json"
require "securerandom"
require "uri"

module OmniAuth
  module Strategies
    # Panamá Conecta's documented SSO flow is a token handoff, not OAuth2's
    # authorization-code flow. Keep the OAuth2 base for OmniAuth's auth hash
    # helpers, but implement the request and callback phases for this provider.
    class PanamaConecta < OmniAuth::Strategies::OAuth2
      option :name, "panama_conecta"
      option :client_id, ENV.fetch("CONECTA_CLIENT_ID", nil)
      option :client_domain, ENV.fetch("CONECTA_CLIENT_DOMAIN", nil)
      # Panamá Conecta supplied one clientSecretToken; it is used both in the
      # login URL and as the institution secret when validating the user JWT.
      option :client_secret, ENV.fetch("CONECTA_CLIENT_TOKEN", nil)
      option :client_token, ENV.fetch("CONECTA_CLIENT_TOKEN", nil)
      option :client_options, {
        site: ENV.fetch("CONECTA_SITE", nil)
      }
      option :api_site, ENV.fetch("CONECTA_API_SITE", nil)
      option :app_type, ENV.fetch("CONECTA_APP_TYPE", "web")
      option :service_sso_path, "/api/sso/service-sso"
      option :user_info_path, "/api/user/user-info"

      uid { verification_marker }
      info { conecta_email ? { email: conecta_email } : {} }

      def request_phase
        return fail!(:missing_client_token) if options.client_token.to_s.empty?
        return fail!(:missing_client_credentials) if options.client_id.to_s.empty? || options.client_secret.to_s.empty?

        client_domain = configured_client_domain

        service_response = api_connection.post(options.service_sso_path) do |request|
          request.headers["Content-Type"] = "application/json"
          request.headers["User-Agent"] = "Ruby/#{RUBY_VERSION}"
          request.headers["Accept"] = "application/json"
          request.headers["Origin"] = options.client_options[:site].to_s.sub(%r{/+$}, "")
          request.headers["referer"] = client_domain
          request.body = JSON.generate(
            clientToken: options.client_token
          )
        end

        service_data = parse_response(service_response)
        domain = service_data.dig("result", "data", "clientdomain")
        client_type = service_data.dig("result", "data", "clienttype")
        return fail!(:invalid_client_domain) if domain.to_s.empty?

        query = URI.encode_www_form(
          accessToken: options.client_token,
          ownDomain: domain,
          appType: options.app_type,
          clientType: client_type
        )
        redirect("#{options.client_options[:site].to_s.sub(%r{/+$}, "")}/sso/login?#{query}")
      rescue Faraday::ConnectionFailed, Faraday::TimeoutError, Faraday::SSLError
        log_provider_error("service-sso connection failed")
        fail!(:failed_to_connect)
      rescue Faraday::Error, JSON::ParserError, KeyError
        log_provider_error("service-sso response was invalid")
        fail!(:invalid_response)
      end

      def callback_phase
        stored_sign_in
        # return fail!(:csrf_detected, CallbackError.new(:csrf_detected, "CSRF detected")) if csrf_detected?

        # AIG's sample slices the raw query string; Rack params converts literal '+' to a space.
        token = raw_query_param("token")
        return fail!(:missing_token) unless token.is_a?(String) && !token.empty?

        response = api_connection.post(options.user_info_path) do |request|
          request.headers["Authorization"] = "Bearer #{token}"
          request.headers["Content-Type"] = "application/json"
          request.headers["Origin"] = options.client_options[:site].to_s.sub(%r{/+$}, "")
          request.headers["Referer"] = configured_client_domain
        end
        result = parse_response(response).fetch("result")
        profile = result.fetch("data", result) if result.is_a?(Hash)
        return fail!(:invalid_credentials) unless profile.is_a?(Hash)

        @verification_marker = Dbc::PanamaConectaMarker.generate(profile["cedula"].presence || profile["identification"])
        return fail!(:invalid_credentials) unless verification_marker

        @conecta_email = email_from(profile)
        env["omniauth.auth"] = auth_hash
        call_app!
      rescue Faraday::Error, JSON::ParserError, KeyError
        log_provider_error("user validation request failed")
        fail!(:invalid_credentials)
      end

      # This provider's callback token is one-time input to user validation, not a credential to
      # retain. Override the OAuth2 fetcher method because OmniAuth merges inherited DSL blocks.
      def credentials
        {}
      end

      private

      def log_provider_error(message)
        Rails.logger.error("[PanamaConecta] #{message}") if defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
        log :error, message
      end

      # Preserve the callback value exactly as supplied. The integration sample reads search.slice(7)
      # rather than URLSearchParams, so decoding '+' as a form-space would corrupt the token.
      def raw_query_param(name)
        request.env.fetch("QUERY_STRING", "").split("&").each do |pair|
          key, value = pair.split("=", 2)
          return value.to_s if key == name
        end
        nil
      end

      def api_connection
        @api_connection ||= Faraday.new(url: options.api_site)
      end

      attr_reader :verification_marker, :conecta_email

      # An unusable address counts as missing, so the participant is asked for one.
      def email_from(profile)
        return unless Dbc::PanamaConectaVerification.use_email?

        value = profile["correo_electronico"].presence || profile["email"]
        return unless value.is_a?(String)

        email = value.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "").downcase
        email if email.match?(Devise.email_regexp) && !email.match?(/[[:space:][:cntrl:]\p{Cf}]/)
      end

      def configured_client_domain
        options.client_domain.presence || request.base_url
      end

      def parse_response(response)
        raise Faraday::Error, "Panamá Conecta returned HTTP #{response.status}" unless response.success?

        body = begin
          JSON.parse(response.body)
        rescue JSON::ParserError
          content_type = response.headers["content-type"] || "unknown content type"
          endpoint = response.env.url.path
          raise Faraday::Error, "Expected JSON from #{endpoint}; received HTTP #{response.status} with #{content_type}"
        end
        raise Faraday::Error, "Panamá Conecta rejected the request" if body["status"] == false

        body
      end
    end
  end
end
