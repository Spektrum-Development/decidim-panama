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
    package: "decidim-proposals",
    files: {
      "/app/commands/decidim/proposals/admin/answer_proposal.rb" => "04a1391daacc5f82eaffd675fde73b8f",
      "/app/commands/decidim/proposals/admin/publish_answers.rb" => "1cfb8747b23b3fcc2f74330b5a367ba0",
      "/app/commands/decidim/proposals/publish_proposal.rb" => "e09c81d15493760f736d6b2020bae98c",
      "/app/controllers/decidim/proposals/admin/proposals_controller.rb" => "47dc8a8344f68eac1c60dec3d1010484",
      "/app/controllers/decidim/proposals/proposals_controller.rb" => "5f0946cb500e390a4a8f02857fbe9646",
      "/app/models/decidim/proposals/proposal.rb" => "05343598f7597da73bd32e1359420209",
      "/app/presenters/decidim/proposals/admin_log/proposal_presenter.rb" => "7504dcfe193a7ef00fefbb199b167662",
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
