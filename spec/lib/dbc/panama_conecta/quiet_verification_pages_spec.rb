# frozen_string_literal: true

require "rails_helper"

RSpec.describe Dbc::PanamaConecta::QuietVerificationPages do
  subject(:middleware) { described_class.new(app) }

  let(:app) { double(:app) }
  let(:response) { [200, {}, ["ok"]] }

  describe "#call" do
    [
      "/authorizations",
      "/en/authorizations",
      "/es/authorizations/new",
      "/users/auth/panama_conecta",
      "/users/auth/panama_conecta/callback",
      "/en/omniauth_registrations.user"
    ].each do |path|
      it "silences routine logs for #{path}" do
        env = { "PATH_INFO" => path }
        allow(app).to receive(:call).with(env).and_return(response)
        expect(Rails.logger).to receive(:silence).with(Logger::ERROR).and_yield

        expect(middleware.call(env)).to eq(response)
      end
    end

    it "silences routine logs for Panamá Conecta's OmniAuth failure route" do
      env = {
        "PATH_INFO" => "/users/auth/failure",
        "QUERY_STRING" => "strategy=panama_conecta&message=invalid_credentials"
      }
      allow(app).to receive(:call).with(env).and_return(response)
      expect(Rails.logger).to receive(:silence).with(Logger::ERROR).and_yield

      expect(middleware.call(env)).to eq(response)
    end

    it "does not silence logs for another provider's OmniAuth failure" do
      env = {
        "PATH_INFO" => "/users/auth/failure",
        "QUERY_STRING" => "strategy=another_provider"
      }
      allow(app).to receive(:call).with(env).and_return(response)
      expect(Rails.logger).not_to receive(:silence)

      expect(middleware.call(env)).to eq(response)
    end

    it "does not silence logs for unrelated requests" do
      env = { "PATH_INFO" => "/en/participatory_processes" }
      allow(app).to receive(:call).with(env).and_return(response)
      expect(Rails.logger).not_to receive(:silence)

      expect(middleware.call(env)).to eq(response)
    end
  end
end
