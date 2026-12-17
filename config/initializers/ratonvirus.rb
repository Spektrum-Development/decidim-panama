# frozen_string_literal: true

Ratonvirus.configure do |config|
  config.scanner = :clamby, {
    clamby: {
      daemonize: true,
      config_file: "/etc/clamav/clamd.conf"
    }
  }
  config.storage = :multi, {
    storages: [:filepath, :active_storage]
  }
end
