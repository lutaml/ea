# frozen_string_literal: true

module Ea
  module Cli
    module Command
      # `ea model:lint FILE [--format=report|json|table] [--json] [--rule=NAME]`
      #
      # Reports what a lookup by name cannot answer, what a diagram will
      # order by name, and what no tree walk or connector can reach.
      # Exit 1 when an error-severity finding is reported.
      class ModelLint < Base
        COLUMNS = %i[severity rule element_name message].freeze

        def call
          report = Ea::ModelLint::Engine.new(document, rules: selected_rules)
                                        .report(source: file_path)
          case output_format
          when "json"
            puts report.to_json
          when "table"
            formatter.render(rows_for(report), columns: COLUMNS)
          else
            puts Ea::ModelLint::TextReporter.new(report).render
          end
          exit(1) if report.error_count.positive?
        end

        private

        def document
          @document ||= load_document(file_path)
        end

        def output_format
          return "json" if options[:json]

          options[:format].to_s
        end

        def selected_rules
          return unless options[:rule]

          needle = options[:rule].to_s.downcase
          Ea::ModelLint::Engine::DEFAULT_RULES.select do |rule|
            rule.name.downcase.include?(needle)
          end
        end

        def rows_for(report)
          report.findings.map do |finding|
            [finding.severity, finding.rule, finding.element_name,
             finding.message]
          end
        end
      end
    end
  end
end
