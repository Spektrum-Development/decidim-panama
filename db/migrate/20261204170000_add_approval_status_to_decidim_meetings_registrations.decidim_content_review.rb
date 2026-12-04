# frozen_string_literal: true

# This migration comes from decidim_content_review (originally 20261204170000)
class AddApprovalStatusToDecidimMeetingsRegistrations < ActiveRecord::Migration[8.1]
  def change
    add_column :decidim_meetings_registrations, :approval_status, :string, default: "interest", null: false
    add_check_constraint :decidim_meetings_registrations, "approval_status IN ('interest', 'confirmed', 'declined')",
                         name: "decidim_meetings_registrations_approval_status_check"
  end
end
