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

        pending.sort_by(&:decidim_user_id).each do |registration|
          registration.update!(approval_status: decision)
          award_attendance_score(registration)
          MeetingRegistrationNotifications.deliver_after_commit(registration)
        end
        :ok
      end

      def award_attendance_score(registration)
        return unless registration.approval_confirmed? && registration.attendance_score_awarded == false

        registration.user.with_lock do
          Decidim::Gamification.increment_score(registration.user, :attended_meetings)
        end
        registration.update!(attendance_score_awarded: true)
      end

      def enough_places?(count)
        meeting.available_slots.zero? || count <= meeting.remaining_slots
      end
    end
  end
end
