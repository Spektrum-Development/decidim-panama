# frozen_string_literal: true

module Decidim
  # Extra User Fields still uses this exception to request terms acceptance
  # during OmniAuth registration. Decidim 0.32 broadcasts that outcome directly.
  class NeedTosAcceptance < StandardError; end unless const_defined?(:NeedTosAcceptance, false)
end
