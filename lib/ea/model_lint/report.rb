# frozen_string_literal: true

module Ea
  module ModelLint
    # The findings for one model. Serialization is the framework's
    # (`to_json`), so automation reads the same shape the text shows.
    class Report < Lutaml::Model::Serializable
      attribute :source, :string
      attribute :findings, Finding, collection: true, initialize_empty: true

      json do
        map "source", to: :source
        map "findings", to: :findings, render_empty: true
      end

      def error_count
        findings.count(&:error?)
      end

      def warning_count
        findings.size - error_count
      end

      def findings_for(rule)
        findings.select { |finding| finding.rule == rule.to_s }
      end
    end
  end
end
