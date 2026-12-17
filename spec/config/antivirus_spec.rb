# frozen_string_literal: true

require "open3"

RSpec.describe "Antivirus boot configuration" do
  def antivirus_loaded?(value)
    env = { "RAILS_ENV" => "test", "WITH_ANTIVIRUS" => value }
    script = 'require_relative "config/application"; puts !!defined?(Decidim::Antivirus)'
    output, error, status = Open3.capture3(env, RbConfig.ruby, "-e", script)
    raise error unless status.success?

    output.lines.last.strip == "true"
  end

  [nil, "", " ", "false", "0", "NO", "False"].each do |value|
    it "skips antivirus with WITH_ANTIVIRUS=#{value.inspect}" do
      expect(antivirus_loaded?(value)).to be(false)
    end
  end

  ["true", "1", "off", "f", " false "].each do |value|
    it "loads antivirus with WITH_ANTIVIRUS=#{value}" do
      expect(antivirus_loaded?(value)).to be(true)
    end
  end
end
