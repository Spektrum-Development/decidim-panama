# frozen_string_literal: true

module Decidim
  module ContentReview
    class OpinionReview
      def initialize(user, kinds)
        @user = user
        @kinds = kinds
        @templates = {}
      end

      def eligible?(proposal)
        return false unless @kinds.quick?(proposal)
        return false if proposal.withdrawn? || proposal.emendation? || proposal.attachments.any?
        return false if existing_answer?(proposal)

        component = proposal.component
        component.settings.proposal_answering_enabled? && component.current_settings.proposal_answering_enabled? && template(component).present?
      end

      def publish(scope, ids)
        return false if ids.empty?

        Decidim::Proposals::Proposal.transaction do
          proposals = scope.where(id: ids).reorder(:id).lock("FOR UPDATE OF decidim_proposals_proposals").to_a
          next false unless proposals.size == ids.size && proposals.all? { |proposal| eligible?(proposal) }

          forms = proposals.index_with { |proposal| answer_form(proposal.component) }
          next false unless forms.values.all?(&:valid?)

          save_answers!(forms)
          publish_answers!(proposals)
          true
        end
      end

      private

      def existing_answer?(proposal)
        proposal.answered? || proposal.proposal_state || proposal.answer.present? || proposal.state_published_at?
      end

      def save_answers!(forms)
        forms.each do |proposal, form|
          result = Decidim::Proposals::Admin::AnswerProposal.call(form, proposal)
          raise ActiveRecord::Rollback unless result.has_key?(:ok)
        end
      end

      def publish_answers!(proposals)
        proposals.group_by(&:component).each do |component, group|
          next if component.current_settings.publish_answers_immediately?

          result = Decidim::Proposals::Admin::PublishAnswers.call(component, @user, group.map(&:id))
          raise ActiveRecord::Rollback unless result.has_key?(:ok)
        end
      end

      def template(component)
        return @templates[component.id] if @templates.has_key?(component.id)

        state = Decidim::Proposals::ProposalState.find_by(component:, token: "reviewed")
        @templates[component.id] = reviewed_template(component, state) if state
      end

      def reviewed_template(component, state)
        candidate = Decidim::Templates::Template.where(organization: @user.organization, templatable: component, target: "proposal_answer")
                                                .find_by("name->>'en' = ?", "Reviewed")
        return unless candidate&.field_values&.dig("proposal_state_id").to_s == state.id.to_s
        return if candidate.description.blank?
        return if AnswerTranslations.enabled? && AnswerTranslations.missing_locales(candidate.description, @user.organization).any?

        candidate
      end

      def answer_form(component)
        Decidim::Proposals::Admin::ProposalAnswerForm.from_params(internal_state: "reviewed", answer: template(component).description)
                                                     .with_context(current_user: @user, current_component: component, current_organization: @user.organization)
      end
    end
  end
end
