# frozen_string_literal: true

require "rails_helper"

# We make sure that the checksum of the file overriden is the same
# as the expected. If this test fails, it means that the overriden
# file should be updated to match any change/bug fix introduced in the core
checksums = [
  {
    package: "decidim-core",
    files: {
      "/app/cells/decidim/documents_panel_cell.rb" => "d989d0f54dfc68ec84a1512b322fc210",
      "/app/cells/decidim/images_panel/show.erb" => "f6bd65b76e3b76cfb4ef3e27dc1425f4",
      "/app/cells/decidim/images_panel_cell.rb" => "9ed334802ab74a8cd8fe9804313fc3d3",
      "/app/presenters/decidim/admin_log/attachment_presenter.rb" => "54f21dec54fbea236d5d53974ccd807c",
      "/app/views/decidim/application/_document.html.erb" => "0a72a1264dda68add5c4a439cc09f0d4"
    }
  },
  {
    package: "decidim-forms",
    files: {
      "/app/views/decidim/forms/questionnaires/_questionnaire.html.erb" => "18e9ea2f277264e4738b8de3e32886a1"
    }
  },
  {
    package: "decidim-meetings",
    files: {
      "/app/cells/decidim/meetings/cancel_registration_meeting_button_cell.rb" => "960ca4ab0111aa9d490d9b37cf2deeb6",
      "/app/cells/decidim/meetings/join_meeting_button/registration_modal.erb" => "8baf2f2cac4c23cbbae6fe2bb2457549",
      "/app/cells/decidim/meetings/join_meeting_button_cell.rb" => "6dcb71229b789b7ceef2736c2322fc7c",
      "/app/commands/decidim/meetings/admin/mark_as_attendee.rb" => "4989a2060e78e3f63a81c795fed946a2",
      "/app/commands/decidim/meetings/join_meeting.rb" => "a16c129d870df19bf4b3fadffb88d738",
      "/app/commands/decidim/meetings/leave_meeting.rb" => "404a0a5bf9ac0b184129abbfe263d898",
      "/app/controllers/decidim/meetings/admin/registrations_attendees_controller.rb" => "fc4d57b835756476f41b407b6c5eda0b",
      "/app/controllers/decidim/meetings/admin/registrations_controller.rb" => "cffd1e33ae0983d796306af837ad66fb",
      "/app/controllers/decidim/meetings/registrations_controller.rb" => "fc093af480b1ff8d9e16da9608d4a58a",
      "/app/forms/decidim/meetings/admin/close_meeting_form.rb" => "de3f7cce87a91154e05122c2b44db045",
      "/app/forms/decidim/meetings/admin/meeting_registrations_form.rb" => "327c1305f3e0151a04cc50eb9deb7aab",
      "/app/forms/decidim/meetings/admin/validate_registration_code_form.rb" => "f5ed6a56f43c9f9ef04e3eface3731a7",
      "/app/forms/decidim/meetings/close_meeting_form.rb" => "9ccf72f8fa7d10e107e4561c033a7a63",
      "/app/jobs/decidim/meetings/promote_from_waitlist_job.rb" => "e282f72cf4fd40805ce6778cf8325e5f",
      "/app/models/decidim/meetings/meeting.rb" => "0f787e5cbec87a936b877ec10d23f725",
      "/app/models/decidim/meetings/registration.rb" => "6c0b6535377adfe78dc20d735da9a976",
      "/app/serializers/decidim/meetings/download_your_data_registration_serializer.rb" => "c75c31912d911dc1a93f6ffd2a394fde",
      "/app/serializers/decidim/meetings/registration_serializer.rb" => "7aad7239fff78f1a6f9c78d054a2a9ef",
      "/app/views/decidim/meetings/admin/registrations/edit.html.erb" => "15ed510ede9ff409beb9efc12df69234",
      "/app/views/decidim/meetings/admin/registrations_attendees/index.html.erb" => "0b242029f7ec2d4791c4ff4d238d88cd",
      "/app/views/decidim/meetings/meetings/_meeting_aside.html.erb" => "de3b6c01eb6e670b63361026d4776953"
    }
  },
  {
    package: "decidim-proposals",
    files: {
      "/app/commands/decidim/proposals/admin/answer_proposal.rb" => "04a1391daacc5f82eaffd675fde73b8f",
      "/app/commands/decidim/proposals/admin/publish_answers.rb" => "1cfb8747b23b3fcc2f74330b5a367ba0",
      "/app/commands/decidim/proposals/publish_proposal.rb" => "e09c81d15493760f736d6b2020bae98c",
      "/app/controllers/decidim/proposals/admin/proposal_answers_controller.rb" => "84aaa6d5fa595a87b77de10b0103a958",
      "/app/controllers/decidim/proposals/admin/proposals_controller.rb" => "47dc8a8344f68eac1c60dec3d1010484",
      "/app/controllers/decidim/proposals/proposals_controller.rb" => "5f0946cb500e390a4a8f02857fbe9646",
      "/app/forms/decidim/proposals/admin/proposal_answer_form.rb" => "0555c4f42e15e8b1d65d6cacc9ed8536",
      "/app/models/decidim/proposals/proposal.rb" => "05343598f7597da73bd32e1359420209",
      "/app/presenters/decidim/proposals/admin_log/proposal_presenter.rb" => "7504dcfe193a7ef00fefbb199b167662",
      "/app/views/decidim/proposals/admin/proposals/_actions.html.erb" => "d6e35588d5b68c73d92cb43aa537b93e",
      "/app/views/decidim/proposals/admin/proposals/_proposal-tr.html.erb" => "608af89f7bfa800fe2e3c853f8e2ace0"
    }
  }
]

describe "Overriden files", type: :view do
  checksums.each do |item|
    item[:files].each do |file, signature|
      it "#{item[:package]}#{file} matches checksum" do
        gem_dir = Gem::Specification.find_by_name(item[:package]).gem_dir
        expect(md5("#{gem_dir}#{file}")).to eq(signature)
      end
    end
  end

  private

  def md5(file)
    Digest::MD5.hexdigest(File.read(file))
  end
end
