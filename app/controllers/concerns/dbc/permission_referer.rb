# frozen_string_literal: true

module Dbc
  module PermissionReferer
    protected

    def user_has_no_permission_referer
      referer = super
      return if referer.blank?

      uri = URI.parse(referer)
      return if uri.host != request.host || dbc_account_page?(uri.path)

      referer
    rescue URI::InvalidURIError
      nil
    end

    private

    def dbc_account_page?(path)
      path = ActionDispatch::Journey::Router::Utils.normalize_path(path)

      Decidim::Core::Engine.routes.routes.any? do |route|
        route.defaults[:controller].to_s.start_with?("decidim/devise/") && route.path.match?(path)
      end
    end
  end
end
