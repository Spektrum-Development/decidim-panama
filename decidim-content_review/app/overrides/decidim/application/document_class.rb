# frozen_string_literal: true

Deface::Override.new(
  virtual_path: "decidim/application/_document",
  name: "content_review_document_class",
  add_to_attributes: "div[data-erb-id*='dom_id(document)']",
  attributes: { class: "content-review-document" }
)
