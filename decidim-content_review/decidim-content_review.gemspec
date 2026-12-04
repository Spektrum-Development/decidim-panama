# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = "decidim-content_review"
  spec.version = "0.1.0"
  spec.authors = ["Spektrum Development"]
  spec.summary = "Content review for Decidim"
  spec.homepage = "https://github.com/Spektrum-Development/decidim-panama"
  spec.license = "AGPL-3.0"
  spec.required_ruby_version = ">= 3.4"
  spec.files = Dir["{app,config,db,lib}/**/*", "db/migrate/.keep"]

  spec.add_dependency "decidim-meetings", "~> 0.32.0"
  spec.add_dependency "decidim-proposals", "~> 0.32.0"
end
