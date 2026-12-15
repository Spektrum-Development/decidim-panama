# frozen_string_literal: true

# Without this, signing in straight to a page that refuses the user ends in a redirect loop.
Rails.application.config.to_prepare do
  [Decidim::ApplicationController, Decidim::Admin::ApplicationController].each do |controller|
    controller.prepend(Dbc::PermissionReferer)
  end
end
