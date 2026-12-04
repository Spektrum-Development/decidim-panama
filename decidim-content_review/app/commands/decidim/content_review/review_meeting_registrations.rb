# frozen_string_literal: true

module Decidim
  module ContentReview
    class ReviewMeetingRegistrations < Decidim::Command
      DECISIONS = %w(confirmed declined).freeze

      def initialize(meeting, registration_ids, decision)
        @meeting = meeting
        @registration_ids = registration_ids.map(&:to_s).uniq
        @decision = decision
      end

      def call
        return broadcast(:invalid) if registration_ids.empty? || registration_ids.any? { |id| !id.match?(/\A[1-9]\d*\z/) } || DECISIONS.exclude?(decision)

        result = meeting.with_lock do
          registrations = meeting.registrations.where(id: registration_ids, approval_status: ["interest", decision]).order(:id).lock.to_a
          apply_decision(registrations)
        end
        broadcast(result)
      end

      private

      attr_reader :meeting, :registration_ids, :decision

      def apply_decision(registrations)
        return :invalid unless registrations.size == registration_ids.size

        pending = registrations.select(&:approval_interest?)
        return :no_changes if pending.empty?
        return :capacity_exceeded if decision == "confirmed" && !enough_places?(pending.size)

        pending.each do |registration|
          registration.update!(approval_status: decision)
          MeetingRegistrationNotifications.deliver_after_commit(registration)
        end
        :ok
      end

      def enough_places?(count)
        meeting.available_slots.zero? || count <= meeting.remaining_slots
      end
    end
  end
end
