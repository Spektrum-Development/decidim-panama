# frozen_string_literal: true

module Decidim
  module ContentReview
    module JoinMeetingInterestButton
      INTEREST_MODAL_PATH = Engine.root.join("app/cells/decidim/meetings/join_meeting_button").to_s.freeze

      private

      def i18n_join_text
        return super unless interest_registration? && available_slots?

        I18n.t("decidim.content_review.meeting_registration.register_interest")
      end

      def render_to_string(options, &)
        return super unless options[:view] == "registration_modal" && interest_registration?

        super(options.merge(view: "interest_registration_modal", prefixes: [INTEREST_MODAL_PATH]), &)
      end

      def interest_registration?
        model.on_this_platform? && model.registration_approval_required?
      end
    end
  end
end
