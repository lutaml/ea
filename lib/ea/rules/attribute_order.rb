# frozen_string_literal: true

module Ea
  module Rules
    # EA lists an element's attributes by position and, where two share one,
    # by name; its XMI export writes them in that order.
    module AttributeOrder
      module_function

      # @param attribute [Ea::Qea::Models::EaAttribute] an attribute row
      # @return [Array(Integer, String)] the attribute's sort key
      def key(attribute)
        [attribute.pos || 0, attribute.name.to_s.downcase]
      end
    end
  end
end
