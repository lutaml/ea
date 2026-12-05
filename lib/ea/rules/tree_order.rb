# frozen_string_literal: true

module Ea
  module Rules
    # EA's project-tree order: positioned elements by tree position, the
    # unpositioned ones first and alphabetically by name. The XMI export
    # follows it, so it decides which of two same-named elements a lookup
    # offers first.
    module TreeOrder
      module_function

      # @param element [Models::EaObject, Models::EaPackage] a tree-placed row
      # @return [Array(Integer, String)] the element's sort key
      def key(element)
        [element.sort_position, element.name.to_s.downcase]
      end

      # The element a lookup offers first among same-named candidates:
      # the one earliest in the project-tree order.
      #
      # @param candidates [Array<Models::EaObject, Models::EaPackage>] same-named rows
      # @return [Models::EaObject, Models::EaPackage, nil] the first in tree order
      def resolve(candidates)
        candidates.min_by { |element| key(element) }
      end
    end
  end
end
