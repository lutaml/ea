# frozen_string_literal: true

module Ea
  module ModelLint
    module Rules
      # Attributes that share a tree position. EA orders such a tie by
      # name, so a diagram's attribute order is not the row order.
      class SharedAttributePositions < Base
        RULE = "shared_attribute_positions"

        def findings
          classifiers.flat_map do |classifier|
            classifier.properties.select(&:position)
                      .group_by(&:position)
                      .sort.flat_map do |position, properties|
              next [] unless properties.size > 1

              names = properties.map(&:name).sort_by(&:downcase)
              [finding(RULE, "warning", classifier,
                       "\"#{classifier.name}\" attributes share position " \
                       "#{position}: #{names.join(", ")} (EA orders ties " \
                       "by name)",
                       package: package_path(classifier))]
            end
          end
        end
      end
    end
  end
end
