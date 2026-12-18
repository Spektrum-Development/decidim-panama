# frozen_string_literal: true

require "rails_helper"

# We make sure that the checksum of the file overriden is the same
# as the expected. If this test fails, it means that the overriden
# file should be updated to match any change/bug fix introduced in the core
checksums = [
  {
    package: "decidim-core",
    files: {
      "/app/cells/decidim/newsletter_templates/basic_only_text/show.erb" => "7d9d4f2ab8897143fe66e8ac8db2cedb",
      "/app/cells/decidim/newsletter_templates/image_text_cta/show.erb" => "08881fe2df7d87db0497376b08821594",
      "/app/cells/decidim/newsletter_templates/image_text_cta_cell.rb" => "c207596249ab98c7c54f59ed16ed812f",
      "/app/commands/decidim/destroy_account.rb" => "21f77fda66ae9604c8560dacbd5a16ce",
      "/app/controllers/concerns/decidim/devise_authentication_methods.rb" => "b7b697dd30a2272d0526b85c5bcbcfca",
      "/app/controllers/concerns/decidim/has_stored_path.rb" => "7fed2b7044eb9c39cc8c5581d41bc774",
      "/app/controllers/concerns/decidim/locale_switcher.rb" => "1f243a65f0da2fa4d770f30e9ef413d4",
      "/app/controllers/concerns/decidim/needs_permission.rb" => "7bc75c9e91bf849c81fe435172cff18f",
      "/app/controllers/decidim/account_controller.rb" => "30e1923e2f1132f5853f159ea8b6abce",
      "/app/controllers/decidim/application_controller.rb" => "54cd51167419d3275816bad4cbf1b378",
      "/app/controllers/decidim/devise/confirmations_controller.rb" => "b4e42feeae36fe9d6d6947609d4e9596",
      "/app/controllers/decidim/devise/invitations_controller.rb" => "3f7224ebdf7eb3ad2d550344021c795f",
      "/app/controllers/decidim/devise/omniauth_registrations_controller.rb" => "619dc5d9840b4c06611a502057753e6f",
      "/app/controllers/decidim/devise/passkey_sessions_controller.rb" => "af06cb43d0719e9728c8b621a64e2179",
      "/app/controllers/decidim/devise/passwords_controller.rb" => "48b1503e33e6a6eab732d089597a5ded",
      "/app/controllers/decidim/devise/registrations_controller.rb" => "4dc3a0b53ad33dad3b1ad0851fa2be46",
      "/app/controllers/decidim/devise/sessions_controller.rb" => "6a2f5a481845f82ed9c588979f6fe0d8",
      "/app/controllers/decidim/devise/two_factor_challenges_controller.rb" => "d1db5edf9d4b0d5ebd218a8ec944992f",
      "/app/controllers/decidim/devise/unlocks_controller.rb" => "1945b39b5c270ba39f01b71588528721",
      "/app/forms/decidim/account_form.rb" => "5872f17965919c0754a453ac4eb614df",
      "/app/mailers/decidim/decidim_devise_mailer.rb" => "8301687a53f3a2db3c1d763b79e6d8dc",
      "/app/models/decidim/authorization.rb" => "3666e32b6db0eb4dc3606fd668dc58d3",
      "/app/models/decidim/organization.rb" => "b05e0b590ad49bc65e68eeef7478aaba",
      "/app/models/decidim/user.rb" => "1aadd0eaa2cb85700871371727180751",
      "/app/packs/src/decidim/decidim_application.js" => "0cb463eb49f8694a9b231e3d42be2c05",
      "/app/packs/stylesheets/decidim/decidim_application.scss" => "d91adc1dd80c93ae6c0cb804674f15c6",
      "/app/uploaders/decidim/application_uploader.rb" => "ab48f3fa39e276e6b884798dc38b5f1b",
      "/app/views/decidim/account/delete.html.erb" => "cc67747d2c7ad9bad09444fff1d22fc9",
      "/app/views/decidim/account/show.html.erb" => "1c230c5c6bc02e0bb22e1ea92b0da96c",
      "/app/views/decidim/devise/sessions/new.html.erb" => "2ffa8d726a6834238c51a1982431a248",
      "/app/views/decidim/devise/shared/_omniauth_buttons.html.erb" => "688a13e36af349a91e37b04c6caaa3a9",
      "/app/views/decidim/shared/_login_modal.html.erb" => "046844b67287472089bfc53c05892fd8",
      "/app/views/layouts/decidim/_mailer_logo.html.erb" => "98957c2c401b304e5408973e22bf08f3",
      "/app/views/layouts/decidim/mailer.html.erb" => "6a08103c75e5db737a38cd365428a177",
      "/app/views/layouts/decidim/newsletter_base.html.erb" => "28111c73d348ec8d1cdc1180d3ff5d21",
      "/lib/decidim/asset_router/storage.rb" => "c4664b6a2011847d704d1d03c5323fac",
      "/lib/decidim/core.rb" => "18121db3abb716a585da5e567087b8b9"
    }
  },
  {
    package: "decidim-forms",
    files: {
      "/app/views/decidim/forms/questionnaires/show.html.erb" => "6dd774a19754dc24f1071ec10019b451"
    }
  },
  {
    package: "decidim-proposals",
    files: {
      "/lib/decidim/proposals/component.rb" => "94eaf5edbe5eb3221cdb911725af3660",
      "/lib/decidim/proposals/proposal_serializer.rb" => "eadfc45fe2e1388d579a7ffa2f87c478"
    }
  },
  {
    package: "decidim-surveys",
    files: {
      "/app/controllers/decidim/surveys/surveys_controller.rb" => "b1d457a654119be2ecf7d0f7c88c0a32"
    }
  },
  {
    package: "decidim-system",
    files: {
      "/app/controllers/decidim/system/devise/sessions_controller.rb" => "053bb21538824922f20d31a973ecba58"
    }
  },
  {
    package: "decidim-verifications",
    files: {
      "/app/controllers/decidim/verifications/authorizations_controller.rb" => "c402215dbbb4450d3803caab88d4da1a"
    }
  },
  {
    package: "devise",
    files: {
      "/app/controllers/devise/confirmations_controller.rb" => "89c6298a28e7c59da445875a25adbd58",
      "/app/controllers/devise/registrations_controller.rb" => "924ad87143d833ce8047080a700a1dcc",
      "/lib/devise/controllers/helpers.rb" => "7236ddc8e31c9ed9b0b3b3aef8a8c464",
      "/lib/devise/models/confirmable.rb" => "a0118a7f8de022c5905a4dae0ccd738f"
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
