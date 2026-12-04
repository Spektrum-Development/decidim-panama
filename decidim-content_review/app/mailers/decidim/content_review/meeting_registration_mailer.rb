# frozen_string_literal: true

module Decidim
  module ContentReview
    class MeetingRegistrationMailer < Decidim::ApplicationMailer
      include Decidim::TranslationsHelper
      include ActionView::Helpers::SanitizeHelper

      def status_update(meeting, user, status, code = nil)
        with_user(user) do
          @organization = meeting.organization
          @meeting_url = Decidim::ResourceLocatorPresenter.new(meeting).url
          @registration_code = code if status == "confirmed"
          meeting_title = strip_tags(translated_attribute(meeting.title))
          scope = "decidim.content_review.meeting_registration.email.#{status}"
          @message = I18n.t("body", scope:, meeting_title:)
          attach_calendar(meeting) if status == "confirmed"

          mail(to: user.email, subject: I18n.t("subject", scope:, meeting_title:))
        end
      end

      private

      def attach_calendar(meeting)
        calendar = Icalendar::Calendar.new
        calendar.add_event(Decidim::Meetings::Calendar::MeetingToEvent.new(meeting).event)
        attachments["meeting-calendar-info.ics"] = { mime_type: "text/calendar", content: calendar.to_ical }
      end
    end
  end
end
