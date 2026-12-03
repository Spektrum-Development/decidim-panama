# frozen_string_literal: true

module Decidim
  module ContentReview
    class Engine < ::Rails::Engine
      isolate_namespace Decidim::ContentReview
    end
  end
end
