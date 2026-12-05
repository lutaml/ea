# frozen_string_literal: true

module Ea
  module ModelLint
    module Rules
      # One (package, name) pair that names more than one element. EA's
      # tree order decides which one a lookup offers first; the others
      # are reachable by path only.
      class AmbiguousNames < Base
        RULE = "ambiguous_names"

        def findings
          classifiers.group_by { |classifier| [package_path(classifier), classifier.name] }
                     .filter_map do |(path, name), group|
            next unless group.size > 1

            first = group.first
            finding(RULE, "warning", first,
                    "\"#{name}\" names #{group.size} elements in " \
                    "#{path.inspect}; EA's tree order offers #{first.id} " \
                    "first, then #{group.drop(1).map(&:id).join(", ")}",
                    package: path)
          end
        end
      end
    end
  end
end
