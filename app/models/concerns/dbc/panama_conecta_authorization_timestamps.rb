# frozen_string_literal: true

module Dbc
  module PanamaConectaAuthorizationTimestamps
    HANDLER_NAME = "panama_conecta_handler"

    def grant!
      return super unless name == Dbc::PanamaConectaAuthorizationTimestamps::HANDLER_NAME

      rounded_now = Time.current.utc.beginning_of_hour
      rounded_created_at = created_at ? created_at.utc.beginning_of_hour : rounded_now

      update!(
        created_at: rounded_created_at,
        updated_at: rounded_now,
        granted_at: rounded_now,
        verification_metadata: {},
        verification_attachment: nil
      )
    end
  end
end
