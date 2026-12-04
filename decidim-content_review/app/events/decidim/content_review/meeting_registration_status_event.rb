# frozen_string_literal: true

module Decidim
  module ContentReview
    class MeetingRegistrationStatusEvent < Decidim::Events::BaseEvent
      include Decidim::Events::NotificationEvent

      def notification_title
        message = I18n.t("notification_title", scope: event_name, meeting_title: resource_title)
        code = extra[:registration_code]
        message += " #{I18n.t("decidim.content_review.meeting_registration.registration_code", code:)}" if code.present?
        ERB::Util.html_escape(message)
      end

      def action_cell
        "decidim/notification_actions/buttons"
      end

      def action_data
        [{ i18n_label: "decidim.content_review.meeting_registration.view_meeting", url: resource_path }]
      end
    end
  end
end
