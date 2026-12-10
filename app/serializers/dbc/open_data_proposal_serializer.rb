# frozen_string_literal: true

module Dbc
  # Serializes a proposal for open data, without the names of who liked it.
  class OpenDataProposalSerializer < Decidim::Proposals::ProposalSerializer
    def serialize
      super.tap { |data| data[:likes] = data[:likes].except(:user_likes) }
    end
  end
end
