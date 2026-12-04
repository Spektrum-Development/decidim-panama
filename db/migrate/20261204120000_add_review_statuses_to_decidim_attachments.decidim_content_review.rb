# frozen_string_literal: true

# This migration comes from decidim_content_review (originally 20261204120000)
class AddReviewStatusesToDecidimAttachments < ActiveRecord::Migration[8.1]
  def change
    add_column :decidim_attachments, :content_review_reviewed, :boolean, default: false, null: false
    add_column :decidim_attachments, :content_review_fact_checked, :boolean, default: false, null: false
  end
end
