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

      # The same rule for a canonical Ea::Model::Property, whose
      # position is optional: an unpositioned one keeps its source
      # order before the positioned ones.
      #
      # @param property [Ea::Model::Property]
      # @param index [Integer] the property's place in its owner's list
      # @return [Array(Integer, String, Integer)] the sort key
      def property_key(property, index)
        return [0, "", index] if property.position.nil?

        [property.position, property.name.to_s.downcase, index]
      end
    end
  end
end
