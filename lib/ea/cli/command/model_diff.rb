# frozen_string_literal: true

module Ea
  module Cli
    module Command
      # `ea model:diff OLD NEW [--format=report|json|table] [--json]`
      #
      # Element-level differences between two project files or exports
      # (a .qea beside its XMI export, or two revisions), joined on EA's
      # element ids. Exit 1 when anything differs.
      class ModelDiff < Base
        COLUMNS = %i[kind element_kind element_name detail before after].freeze

        def call
          report = comparator.report(old_source: options[:old],
                                     new_source: options[:new])
          case output_format
          when "json"
            puts report.to_json
          when "table"
            formatter.render(rows_for(report), columns: COLUMNS)
          else
            puts Ea::ModelDiff::TextReporter.new(report).render
          end
          exit(1) unless report.identical?
        end

        private

        def comparator
          @comparator ||= Ea::ModelDiff::Comparator.new(load_document(options[:old]),
                                                        load_document(options[:new]))
        end

        def output_format
          return "json" if options[:json]

          options[:format].to_s
        end

        def rows_for(report)
          report.changes.map do |change|
            [change.kind, change.element_kind, change.element_name,
             change.detail, change.before, change.after]
          end
        end
      end
    end
  end
end
