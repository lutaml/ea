# frozen_string_literal: true

module Ea
  module ModelLint
    # Plain-text rendering of a report: one line per finding, errors
    # before warnings and by rule, then a count per rule.
    class TextReporter
      def initialize(report)
        @report = report
      end

      def render
        lines = ["#{@report.source}: #{@report.findings.size} finding(s)"]
        ordered.each { |finding| lines << format_finding(finding) }
        lines.concat(summary_lines)
        lines.join("\n")
      end

      private

      def ordered
        @report.findings.sort_by do |finding|
          [finding.error? ? 0 : 1, finding.rule, finding.element_name.to_s]
        end
      end

      def format_finding(finding)
        format("%<severity>-7s  %<rule>-26s %<message>s",
               severity: finding.severity.upcase, rule: finding.rule,
               message: finding.message)
      end

      def summary_lines
        return [] if @report.findings.empty?

        counts = @report.findings.group_by(&:rule).transform_values(&:size)
        ["--"] + counts.sort.map { |rule, count| "#{rule}: #{count}" } +
          ["errors: #{@report.error_count}, " \
           "warnings: #{@report.warning_count}"]
      end
    end
  end
end
