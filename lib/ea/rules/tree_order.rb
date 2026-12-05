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
    end
  end
end
