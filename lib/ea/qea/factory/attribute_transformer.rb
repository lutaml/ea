# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      # Transforms EA attributes to UML attributes
      class AttributeTransformer < BaseTransformer
        # Transform EA attribute to UML attribute
        # @param ea_attribute [EaAttribute] EA attribute model
        # @return [Lutaml::Uml::TopElementAttribute] UML attribute
        def transform(ea_attribute)
          return nil if ea_attribute.nil?

          # XMI uses the TYPE's XMI ID, not the attribute's ID
          type_xmi_id = lookup_type_xmi_id(ea_attribute.classifier)

          fields = {
            name: ea_attribute.name,
            type: ea_attribute.type,
            visibility: map_visibility(ea_attribute.scope),
            xmi_id: type_xmi_id || normalize_guid_to_xmi_format(
              ea_attribute.ea_guid, "EAID"
            ),
            id: normalize_guid_to_xmi_format(ea_attribute.ea_guid, "EAID"),
            static: ea_attribute.static? ? "true" : nil,
            is_derived: ea_attribute.derived == "1",
            tagged_values: load_attribute_tags(ea_attribute.id)
          }
          if ea_attribute.lowerbound || ea_attribute.upperbound
            fields[:cardinality] = build_cardinality(
              ea_attribute.lowerbound,
              ea_attribute.upperbound
            )
          end
          unless ea_attribute.notes.nil? || ea_attribute.notes.empty?
            fields[:definition] =
              normalize_note(ea_attribute.notes)
          end

          Lutaml::Uml::TopElementAttribute.instantiate(fields)
        end

        private

        # Look up the type object's XMI ID from classifier
        # @param classifier_id [Integer] Classifier ID
        # @return [String, nil] Type's XMI ID
        def lookup_type_xmi_id(classifier_id)
          return nil if classifier_id.nil? || classifier_id.to_i.zero?

          obj = database.find_object(classifier_id.to_i)
          return nil unless obj

          normalize_guid_to_xmi_format(obj.ea_guid, "EAID")
        end

        # Build cardinality from lower and upper bounds
        # @param lower [String] Lower bound
        # @param upper [String] Upper bound
        # @return [Lutaml::Uml::Cardinality] Cardinality object
        def build_cardinality(lower, upper)
          return nil if lower.nil? && upper.nil?

          Lutaml::Uml::Cardinality.instantiate(
            min: lower || "0",
            max: upper || "*"
          )
        end

        # Load and transform attribute tags for an attribute
        # @param attribute_id [Integer] Attribute ID
        # @return [Array<Lutaml::Uml::TaggedValue>] UML tagged values
        def load_attribute_tags(attribute_id)
          return [] if attribute_id.nil?
          return [] unless database.attribute_tags

          tag_transformer = AttributeTagTransformer.new(database)
          tag_transformer.transform_collection(
            database.attribute_tags_for_element(attribute_id)
          )
        end
      end
    end
  end
end
