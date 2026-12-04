# frozen_string_literal: true

require "rails_helper"
require "decidim/meetings/test/factories"

RSpec.describe "Meeting approval migration" do
  it "backfills interest without changing a pre-existing registration" do
    registration = create(:registration, status: :waiting_list, public_participation: true)
    connection = Decidim::Meetings::Registration.lease_connection
    table = Decidim::Meetings::Registration.quoted_table_name
    query = "SELECT * FROM #{table} WHERE id = #{Integer(registration.id)}"
    require Rails.root.join("db/migrate/20261204170000_add_approval_status_to_decidim_meetings_registrations.decidim_content_review.rb")
    migration = AddApprovalStatusToDecidimMeetingsRegistrations.new

    Decidim::Meetings::Registration.transaction(requires_new: true) do
      migration.migrate(:down)
      legacy_row = connection.select_one(query)
      migration.migrate(:up)
      expect(connection.select_one(query)).to eq(legacy_row.merge("approval_status" => "interest"))
      raise ActiveRecord::Rollback
    end
  end
end
