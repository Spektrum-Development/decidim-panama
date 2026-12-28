# frozen_string_literal: true

module Decidim
  module ContentReview
    class Engine < ::Rails::Engine
      isolate_namespace Decidim::ContentReview

      config.to_prepare do
        Decidim::Meetings::Meeting.prepend(MeetingApproval)
        Decidim::Meetings::Registration.prepend(MeetingRegistrationApproval)
        Decidim::Meetings::JoinMeetingButtonCell.prepend(JoinMeetingInterestButton)
        Decidim::Meetings::CancelRegistrationMeetingButtonCell.prepend(WithdrawMeetingInterestButton)
        Decidim::Meetings::RegistrationsController.prepend(ParticipantMeetingRegistrations)
        Decidim::Meetings::JoinMeeting.prepend(JoinMeetingForApproval)
        Decidim::Meetings::LeaveMeeting.prepend(LeaveMeetingWithApproval)
        Decidim::Meetings::PromoteFromWaitlistJob.prepend(SkipApprovalWaitlistPromotion)
        Decidim::Meetings::CloseMeetingForm.prepend(ApprovedMeetingAttendeeCount)
        Decidim::Meetings::Admin::CloseMeetingForm.prepend(ApprovedMeetingAttendeeCount)
        Decidim::Meetings::Admin::MeetingRegistrationsForm.prepend(ApprovedMeetingCapacity)
        Decidim::Meetings::Admin::RegistrationsController.prepend(AdminMeetingRegistrationApprovals)
        Decidim::Meetings::RegistrationSerializer.prepend(AdminRegistrationApprovalExport)
        Decidim::Meetings::Admin::ValidateRegistrationCodeForm.prepend(ValidateApprovedRegistrationCode)
        Decidim::Meetings::Admin::MarkAsAttendee.prepend(MarkApprovedAttendee)
        Decidim::Meetings::Admin::RegistrationsAttendeesController.prepend(AdminMeetingAttendeeCheckIn)
        Decidim::Meetings::DownloadYourDataRegistrationSerializer.prepend(RegistrationApprovalExport)
        Decidim::DocumentsPanelCell.prepend(DocumentPanelPartials)
        Decidim::ImagesPanelCell.prepend(ImagePanelPartials)
        Decidim::AdminLog::AttachmentPresenter.prepend(DocumentLogPresenter)
        Decidim::Proposals::Proposal.prepend(ProposalReview)
        Decidim::Proposals::AdminLog::ProposalPresenter.prepend(ProposalLogPresenter)
        Decidim::Proposals::PublishProposal.prepend(HoldProposalPublication)
        Decidim::Proposals::ProposalsController.prepend(ParticipantProposals)
        Decidim::Proposals::Admin::ProposalsController.prepend(AdminProposals)
        Decidim::Proposals::Admin::ProposalAnswerForm.prepend(RequiredAnswerTranslations)
        Decidim::Proposals::Admin::ProposalAnswersController.prepend(AdminProposalAnswers)
        Decidim::Proposals::Admin::AnswerProposal.prepend(PublishOnAnswer)
        Decidim::Proposals::Admin::PublishAnswers.prepend(PublishOnBulkAnswer)
      end

      initializer "decidim_content_review.proposal_settings" do
        Decidim.component_registry.find(:proposals).settings(:global) do |settings|
          settings.attribute :hold_participant_proposals_until_state_assigned, type: :boolean, default: false
        end
      end

      initializer "decidim_content_review.meeting_settings" do
        Decidim.component_registry.find(:meetings).settings(:global) do |settings|
          settings.attribute :require_registration_approval, type: :boolean, default: false
        end
      end

      initializer "decidim_content_review.meeting_approval_routes" do
        Decidim::Meetings::AdminEngine.routes do
          get "meetings/:meeting_id/registrations/approval", to: "registrations#approvals", as: :meeting_registration_approvals
          patch "meetings/:meeting_id/registrations/approval", to: "registrations#update_approvals"
        end
      end

      initializer "decidim_content_review.proposal_routes" do
        Decidim::Proposals::Engine.routes do
          get "proposals/:id/review", to: "proposals#review", as: :review_proposal
        end
      end
    end
  end
end
