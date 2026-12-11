# frozen_string_literal: true

require "rails_helper"

RSpec.describe Dbc::LibreTranslate do
  let(:resource) { double("proposal", id: 42) }
  let(:translator) { described_class.new(resource, "title", "<p>Hello</p>", :es, :en) }

  describe "#translate" do
    it "posts the text as HTML and queues Decidim's save job with the translation" do
      request_body = { q: "<p>Hello</p>", source: "en", target: "es", format: "html" }.to_json
      http = instance_double(Net::HTTP)
      response = Net::HTTPOK.new("1.1", "200", "OK")
      allow(response).to receive(:body).and_return(JSON.generate(translatedText: "<p>Hola</p>"))
      allow(http).to receive(:post).and_return(response)
      allow(Net::HTTP).to receive(:start).with(
        "libretranslate",
        5000,
        use_ssl: false,
        open_timeout: 5,
        read_timeout: 120
      ).and_yield(http)
      allow(http).to receive(:post).with(
        "/translate",
        request_body,
        **{ "Content-Type" => "application/json" }
      ).and_return(response)
      expect(Decidim::MachineTranslationSaveJob).to receive(:perform_later).with(
        resource,
        "title",
        :es,
        "<p>Hola</p>"
      )

      translator.translate

      expect(Net::HTTP).to have_received(:start).with(
        "libretranslate",
        5000,
        use_ssl: false,
        open_timeout: 5,
        read_timeout: 120
      )
      expect(http).to have_received(:post).with(
        "/translate",
        request_body,
        **{ "Content-Type" => "application/json" }
      )
    end

    context "when the address is https" do
      before do
        stub_const("Dbc::LibreTranslate::ENDPOINT", URI("https://services.example.org:5000/translate"))
        stub_request(:post, "https://services.example.org:5000/translate").to_return(body: JSON.generate(translatedText: "<p>Hola</p>"))
      end

      it "sends the request over TLS" do
        expect(Decidim::MachineTranslationSaveJob).to receive(:perform_later).with(resource, "title", :es, "<p>Hola</p>")

        translator.translate

        expect(a_request(:post, "https://services.example.org:5000/translate")).to have_been_made.once
      end
    end

    it "does nothing when the text is blank" do
      translator = described_class.new(resource, "title", "  ", :es, :en)

      expect(Net::HTTP).not_to receive(:start)
      expect(Decidim::MachineTranslationSaveJob).not_to receive(:perform_later)

      translator.translate
    end

    it "skips translation to or from Ngäbere" do
      translator = described_class.new(resource, "title", "Hello", :gym, :en)

      expect(Net::HTTP).not_to receive(:start)
      expect(Decidim::MachineTranslationSaveJob).not_to receive(:perform_later)

      translator.translate
    end

    it "raises on an unsuccessful response without including the text" do
      text = "participant's private text"
      translator = described_class.new(resource, "title", text, :es, :en)
      http = instance_double(Net::HTTP)
      response = Net::HTTPServiceUnavailable.new("1.1", "503", "Service Unavailable")
      allow(http).to receive(:post).and_return(response)
      allow(Net::HTTP).to receive(:start).and_yield(http)
      expect(Decidim::MachineTranslationSaveJob).not_to receive(:perform_later)

      error = "LibreTranslate answered 503 for #{resource.class.name} 42 title"
      expect { translator.translate }.to raise_error(RuntimeError, error) { |exception|
        expect(exception.message).not_to include(text)
      }
    end
  end
end
