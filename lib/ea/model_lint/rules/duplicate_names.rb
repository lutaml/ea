# frozen_string_literal: true

module Ea
  module ModelLint
    module Rules
      # A name that means more than one thing: the same classifier name
      # under different packages. A lookup by name alone is ambiguous;
      # the finding lists every package the name occurs in.
      class DuplicateNames < Base
        RULE = "duplicate_names"

        def findings
          classifiers.group_by(&:name).filter_map do |name, group|
            paths = group.map { |classifier| package_path(classifier) }.uniq
            next unless paths.size > 1

            finding(RULE, "warning", nil,
                    "\"#{name}\" occurs in #{paths.size} packages: " \
                    "#{paths.sort.join(", ")}",
                    package: paths.min).tap do |item|
              item.element_name = name
            end
          end
        end
      end
    end
  end
end
