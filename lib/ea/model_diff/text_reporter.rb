# frozen_string_literal: true

module Ea
  module ModelDiff
    # Plain-text rendering of a diff: changes grouped by kind in a fixed
    # order, then a count per kind.
    class TextReporter
      def initialize(report)
        @report = report
      end

      def render
        return "#{@report.old_source} and #{@report.new_source} are identical\n" if @report.identical?

        lines = ["#{@report.old_source} -> #{@report.new_source}: " \
                 "#{@report.changes.size} change(s)"]
        Change::KINDS.each do |kind|
          @report.changes_for(kind).each do |change|
            lines << format("%<kind>-10s %<element_kind>-11s %<detail>s",
                            kind: kind, element_kind: change.element_kind,
                            detail: describe(change))
          end
        end
        lines << "--"
        @report.changes.group_by(&:kind).sort.each do |kind, group|
          lines << "#{kind}: #{group.size}"
        end
        lines.join("\n")
      end

      private

      def describe(change)
        text = "#{change.element_name} (#{change.element_id})"
        text += " #{change.detail}" if change.detail.to_s.size.positive?
        text += ": #{change.before.inspect} -> #{change.after.inspect}" if change.before || change.after
        text
      end
    end
  end
end
