# frozen_string_literal: true

module Decidim
  module ContentReview
    module AdminProposals
      def publish_answers
        return super unless AnswerTranslations.enabled?

        enforce_permission_to :publish_answers, :proposals

        Decidim::Proposals::Admin::PublishAnswers.call(current_component, current_user, proposal_ids) do
          on(:invalid) do |reason|
            message = if reason == :missing_translations
                        t("decidim.content_review.incomplete_answers")
                      else
                        t("decidim.proposals.admin.proposals.publish_answers.select_a_proposal")
                      end
            render "decidim/content_review/admin/incomplete_answers", formats: [:js], locals: { message: }
          end
          on(:ok) { flash.now[:notice] = t("decidim.proposals.publish_answers.success") }
        end
      end

      private

      def collection
        published = super
        held = published.unscope(where: :published_at).drafts.where(id: ProposalReview.submitted_ids)
        published.or(held) # rubocop:disable Decidim/OrganizationScopedFinder -- both branches retain the native component scope
      end
    end
  end
end
