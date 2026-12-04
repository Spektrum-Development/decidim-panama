# frozen_string_literal: true

class AddAttendanceScoreTrackingToMeetingRegistrations < ActiveRecord::Migration[8.1]
  def change
    add_column :decidim_meetings_registrations, :attendance_score_awarded, :boolean
  end
end
