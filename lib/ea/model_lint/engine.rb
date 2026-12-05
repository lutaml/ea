# frozen_string_literal: true

module Ea
  module ModelLint
    # Runs every registered rule over one canonical document. A new
    # question = a new rule class in DEFAULT_RULES; nothing else changes.
    class Engine
      DEFAULT_RULES = [
        Rules::DuplicateNames,
        Rules::AmbiguousNames,
        Rules::SharedAttributePositions,
        Rules::OutsidePackageTree,
        Rules::MissingConnectorEnds
      ].freeze

      # @param document [Ea::Model::Document]
      # @param rules [Array<Class>, nil] rule classes; nil runs them all
      def initialize(document, rules: DEFAULT_RULES)
        @document = document
        @rules = rules.nil? ? DEFAULT_RULES : rules
      end

      # @param source [String] the file the document was read from
      # @return [Ea::ModelLint::Report]
      def report(source:)
        findings = @rules.flat_map { |rule| rule.new(@document).findings }
        Report.new(source: source, findings: findings)
      end
    end
  end
end
