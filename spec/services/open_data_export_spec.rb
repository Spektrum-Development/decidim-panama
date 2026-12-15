# frozen_string_literal: true

require "rails_helper"
require "decidim/proposals/test/factories"

RSpec.describe "Open data export" do
  let(:organization) { create(:organization) }
  let(:component) { create(:proposal_component, participatory_space: create(:participatory_process, organization:)) }
  let(:author) { create(:user, :confirmed, organization:, name: "Ana Autora") }
  let(:liker) { create(:user, :confirmed, organization:, name: "Luis Lector") }
  let(:commenter) { create(:user, :confirmed, organization:, name: "Carla Comentarista") }
  let!(:proposal) { create(:proposal, :with_answer, component:, users: [author], answer: { en: "The official answer" }) }
  let!(:like) { create(:like, resource: proposal, author: liker) }
  let!(:comment) { create(:comment, commentable: proposal, author: commenter, body: "A public comment") }
  let(:path) { Rails.root.join("tmp/open-data-#{SecureRandom.hex(8)}.zip").to_s }
  let(:files) do
    Decidim::OpenDataExporter.new(organization, path).export
    Zip::File.open(path) { |zip| zip.to_h { |entry| [entry.name, entry.get_input_stream.read.force_encoding("UTF-8")] } }
  end

  after { FileUtils.rm_f(path) }

  def dataset(name)
    CSV.parse(files.fetch("#{organization.host}-open-data-#{name}.csv"), headers: true, col_sep: Decidim.default_csv_col_sep)
  end

  it "keeps the taxonomies and leaves out the participant accounts and the moderation records" do
    expect(Decidim.open_data_manifests.map(&:name)).to eq([:taxonomies])
    expect(files.keys).to include("#{organization.host}-open-data-taxonomies.csv", "README.md", "LICENSE.md")
    expect(files.keys.grep(/users|moderat/)).to be_empty
  end

  it "publishes the proposals with their author and the official answer" do
    row = dataset(:proposals).first

    expect(row["id"]).to eq(proposal.id.to_s)
    expect(row["author/name"]).to eq("Ana Autora")
    expect(row["answer/en"]).to eq("The official answer")
  end

  it "publishes how many likes a proposal has without naming who liked it" do
    proposals = dataset(:proposals)

    expect(proposals.headers).to include("likes/total_count")
    expect(proposals.headers).not_to include("likes/user_likes")
    expect(proposals.first["likes/total_count"]).to eq("1")
    expect(files.values.join).not_to include("Luis Lector")
  end

  it "publishes the comments under the name of their author" do
    row = dataset(:proposal_comments).first

    expect(row["author/name"]).to eq("Carla Comentarista")
    expect(row["body"]).to include("A public comment")
  end

  it "keeps the names of who liked a proposal in the admin export" do
    expect(Decidim::Proposals::ProposalSerializer.new(proposal).serialize.dig(:likes, :user_likes)).to eq(["Luis Lector"])
  end

  context "when another organization has proposals" do
    let(:other_organization) { create(:organization) }
    let(:other_component) { create(:proposal_component, participatory_space: create(:participatory_process, organization: other_organization)) }
    let(:other_author) { create(:user, :confirmed, organization: other_organization, name: "Otra Persona") }
    let!(:other_proposal) { create(:proposal, component: other_component, users: [other_author]) }

    it "exports only the proposals of the organization" do
      expect(dataset(:proposals).pluck("id")).to eq([proposal.id.to_s])
      expect(files.values.join).not_to include("Otra Persona")
    end
  end
end
