# frozen_string_literal: true

if defined?(Ratonvirus)
  Ratonvirus.configure do |config|
    config.scanner = :clamby, {
      clamby: {
        daemonize: true,
        config_file: "/etc/clamav/clamd-clamdscan.conf"
      }
    }
    config.storage = :multi, {
      storages: [:filepath, :active_storage]
    }
  end
end
