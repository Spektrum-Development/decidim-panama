# frozen_string_literal: true

module Decidim
  module ContentReview
    class SubmissionKinds
      attr_reader :items, :claim, :root_name

      def initialize(organization)
        @root_name = ENV["CONTENT_REVIEW_KIND_TAXONOMY"].to_s.strip.presence || "Kind of submission"
        claim_name = ENV["CONTENT_REVIEW_FACT_CHECK_TAXONOMY"].to_s.strip.presence || "Factual claim"
        quick_names = ENV["CONTENT_REVIEW_QUICK_TAXONOMIES"].to_s.strip.presence || "Opinion,Personal experience"
        eligible_names = quick_names.split(",").map(&:strip).compact_blank - [claim_name]

        root = organization.taxonomies.roots.find_by("name->>'en' = ?", root_name)
        @items = root ? root.children.to_a : []
        @claim = items.find { |item| item.name["en"] == claim_name }
        @quick = items.select { |item| eligible_names.include?(item.name["en"]) }
      end

      def filter(scope, kind)
        if kind == "quick"
          scope.where(id: matching(scope, @quick)).where.not(id: matching(scope, items - @quick))
        elsif (item = items.find { |entry| entry.id.to_s == kind })
          scope.where(id: matching(scope, [item]))
        else
          scope
        end
      end

      def labels(proposal)
        proposal.taxonomies & items
      end

      def quick?(proposal)
        kinds = labels(proposal)
        kinds.any? && (kinds - @quick).empty?
      end

      private

      def matching(scope, kinds)
        scope.joins(:taxonomies).where(decidim_taxonomies: { id: kinds.map(&:id) }).select(:id)
      end
    end
  end
end
