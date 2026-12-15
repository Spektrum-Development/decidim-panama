# frozen_string_literal: true

module Dbc
  # Warden may look up credentials before the session controller runs its filters.
  module ConectaAuthentication
    def find_for_authentication(conditions)
      staff_route = conditions.dig(:env, "action_dispatch.request.path_parameters", :staff)
      return super unless staff_route || PanamaConectaVerification.login_only?
      return unless staff_route

      user = super
      user if ConectaAccess.staff?(user)
    end
  end
end
