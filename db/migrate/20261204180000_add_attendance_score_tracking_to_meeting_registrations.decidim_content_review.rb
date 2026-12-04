# frozen_string_literal: true

# This migration comes from decidim_content_review (originally 20261204180000)
class AddAttendanceScoreTrackingToMeetingRegistrations < ActiveRecord::Migration[8.1]
  def change
    add_column :decidim_meetings_registrations, :attendance_score_awarded, :boolean
  end
end
