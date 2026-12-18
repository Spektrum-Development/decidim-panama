# frozen_string_literal: true

require "rails_helper"
require "active_support/core_ext/object/blank"
require "uri"
require_relative "../../../../lib/omniauth/strategies/panama_conecta"

module OmniAuth::Strategies
  RSpec.describe PanamaConecta do
    let(:client_id) { "panama-client-id" }
    let(:client_token) { "client+token/base==" }
    let(:client_domain) { "https://panama.example.test" }
    let(:site) { "https://qapanamaconecta.example.test" }
    let(:api_site) { "https://api.example.test" }
    let(:captured_auth) { {} }
    let(:app) do
      lambda do |env|
        captured_auth[:auth] = env["omniauth.auth"]
        [200, { "content-type" => "text/plain" }, ["ok"]]
      end
    end
    let(:strategy) do
      described_class.new(
        app,
        client_id,
        client_token,
        client_token:,
        client_domain:,
        client_options: { site: },
        api_site:,
        app_type: "web"
      )
    end

    def set_request_env(strategy, path, session: {})
      env = Rack::MockRequest.env_for(path, "rack.session" => session)
      strategy.instance_variable_set(:@env, env)
    end

    def faraday_response(payload, path: "/api/sso/service-sso", status: 200)
      env = Faraday::Env.new(
        status:,
        response_body: JSON.generate(payload),
        response_headers: { "content-type" => "application/json" },
        url: URI("#{api_site}#{path}")
      )
      Faraday::Response.new(env)
    end

    def capture_post(connection, response)
      requests = []
      allow(connection).to receive(:post) do |path, &block|
        request = Struct.new(:headers, :body).new({}, nil)
        block.call(request)
        requests << { path:, headers: request.headers, body: request.body }
        response
      end
      requests
    end

    describe "#request_phase" do
      it "fetches the registered domain and redirects with the returned login parameters" do
        connection = double("Faraday connection")
        service_data = {
          "status" => true,
          "result" => { "data" => { "clientdomain" => "https://registered.example.test", "clienttype" => "web" } }
        }
        requests = capture_post(connection, faraday_response(service_data))
        allow(strategy).to receive(:api_connection).and_return(connection)
        set_request_env(strategy, "/users/auth/panama_conecta")

        status, headers, = strategy.request_phase

        expect(status).to eq(302)
        location = URI(headers["location"])
        expect(location.host).to eq("qapanamaconecta.example.test")
        expect(location.path).to eq("/sso/login")
        expect(URI.decode_www_form(location.query).to_h).to include(
          "accessToken" => client_token,
          "ownDomain" => "https://registered.example.test",
          "appType" => "web",
          "clientType" => "web"
        )
        expect(requests).to contain_exactly(
          hash_including(
            path: "/api/sso/service-sso",
            body: JSON.generate(clientToken: client_token),
            headers: hash_including(
              "Content-Type" => "application/json",
              "Accept" => "application/json",
              "User-Agent" => "Ruby/#{RUBY_VERSION}",
              "Origin" => site,
              "referer" => client_domain
            )
          )
        )
      end

      it "uses the current Decidim request host as the referer when no client domain is configured" do
        connection = double("Faraday connection")
        service_data = {
          "status" => true,
          "result" => { "data" => { "clientdomain" => "https://registered.example.test", "clienttype" => "web" } }
        }
        requests = capture_post(connection, faraday_response(service_data))
        allow(strategy).to receive(:api_connection).and_return(connection)
        allow(strategy.options).to receive(:client_domain).and_return(nil)
        set_request_env(strategy, "/users/auth/panama_conecta")

        strategy.request_phase

        expect(requests.first[:headers]["referer"]).to eq("http://example.org")
      end
    end

    describe "#callback_phase" do
      it "rejects a provider ID without a cédula" do
        connection = double("Faraday connection")
        capture_post(connection, faraday_response({ "result" => { "user_id" => "opaque" } }))
        allow(strategy).to receive(:api_connection).and_return(connection)
        set_request_env(strategy, "/users/auth/panama_conecta/callback?token=sample")
        expect(strategy).to receive(:fail!).with(:invalid_credentials)
        strategy.callback_phase
        expect(captured_auth).to be_empty
      end

      it "preserves a literal plus in the callback token and discards all profile data except the keyed marker" do
        fixture_path = File.expand_path("../../../../spec/fixtures/oauth_callback_result.json", __dir__)
        fixture = JSON.parse(File.read(fixture_path))
        connection = double("Faraday connection")
        requests = capture_post(
          connection,
          faraday_response(fixture, path: "/api/user/user-info")
        )
        allow(strategy).to receive(:api_connection).and_return(connection)
        set_request_env(
          strategy,
          "/users/auth/panama_conecta/callback?token=+raw%2Btoken==",
          session: { "omniauth.state" => "pending-state" }
        )

        status, = strategy.callback_phase

        expect(status).to eq(200)
        expect(requests).to contain_exactly(
          hash_including(
            path: "/api/user/user-info",
            headers: hash_including(
              "Authorization" => "Bearer +raw%2Btoken==",
              "Content-Type" => "application/json",
              "Origin" => site,
              "Referer" => client_domain
            )
          )
        )

        auth = captured_auth.fetch(:auth)
        expect(auth.uid).to eq(Dbc::PanamaConectaMarker.generate("0-000-0000"))
        expect(auth.info).to be_empty
        expect(auth.credentials).to be_empty
        expect(auth.extra).to be_blank
      end

      context "when the email from Panamá Conecta is used" do
        before { allow(Dbc::PanamaConectaVerification).to receive(:use_email?).and_return(true) }

        def callback_auth(profile)
          connection = double("Faraday connection")
          capture_post(connection, faraday_response({ "result" => { "data" => { "cedula" => "0-000-0000" }.merge(profile) } }, path: "/api/user/user-info"))
          allow(strategy).to receive(:api_connection).and_return(connection)
          set_request_env(strategy, "/users/auth/panama_conecta/callback?token=sample")
          strategy.callback_phase
          captured_auth.fetch(:auth)
        end

        it "exposes only the email besides the keyed marker" do
          fixture = JSON.parse(File.read(File.expand_path("../../../../spec/fixtures/oauth_callback_result.json", __dir__)))
          auth = callback_auth(fixture.dig("result", "data"))

          expect(auth.uid).to eq(Dbc::PanamaConectaMarker.generate("0-000-0000"))
          expect(auth.info.to_h).to eq("email" => "oauth.user@example.org")
          expect(auth.credentials).to be_empty
          expect(auth.extra).to be_blank
        end

        it "trims and downcases the email and falls back to the email field" do
          expect(callback_auth("correo_electronico" => " \u00A0Bird@Example.ORG\t").info.email).to eq("bird@example.org")
          expect(callback_auth("correo_electronico" => "", "email" => "Robin@example.org").info.email).to eq("robin@example.org")
        end

        it "treats an email it cannot use as missing" do
          ["bird @example.org", "bird@example.org\u200B", "bird\u0000@example.org", "bird@\u00A0example.org", "not-an-address", "@", 42, nil].each do |email|
            expect(callback_auth("correo_electronico" => email).info).to be_empty
          end
        end
      end
    end
  end
end
