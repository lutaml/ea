# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      # Transforms EA connectors (Association type) to UML associations
      class AssociationTransformer < BaseTransformer
        # Transform EA connector to UML association
        # @param ea_connector [EaConnector] EA connector model
        # @return [Lutaml::Uml::Association] UML association
        def transform(ea_connector)
          return nil if ea_connector.nil?
          return nil unless ea_connector.association?

          Lutaml::Uml::Association.new.tap do |assoc|
            # Map basic properties
            assoc.name = ea_connector.name unless
              ea_connector.name.nil? || ea_connector.name.empty?
            assoc.xmi_id = normalize_guid_to_xmi_format(ea_connector.ea_guid,
                                                        "EAID")

            # Map source (owner) end
            source_obj = find_object(ea_connector.start_object_id)
            if source_obj
              assoc.owner_end = source_obj.name
              assoc.owner_end_xmi_id = normalize_guid_to_xmi_format(
                source_obj.ea_guid, "EAID"
              )
              assoc.owner_end_attribute_name = ea_connector.sourcerole
              assoc.owner_end_cardinality = build_cardinality(
                ea_connector.sourcecard
              )
            end

            # Map target (member) end
            target_obj = find_object(ea_connector.end_object_id)
            if target_obj
              assoc.member_end = target_obj.name
              assoc.member_end_xmi_id = normalize_guid_to_xmi_format(
                target_obj.ea_guid, "EAID"
              )
              assoc.member_end_attribute_name = ea_connector.destrole
              assoc.member_end_cardinality = build_cardinality(
                ea_connector.destcard
              )
            end

            # Map definition/notes — the member end's own note stands
            # ahead of the connector's, as the XMI route reads them.
            definition = association_definition(ea_connector)
            assoc.definition = definition if definition

            # Map stereotype
            assoc.stereotype = [ea_connector.stereotype] if ea_connector.stereotype && !ea_connector.stereotype.empty?

            # Load and transform tagged values
            assoc.tagged_values = load_tagged_values(ea_connector.ea_guid)
          end
        end

        private

        # The row's definition: the note on the member end — the connector
        # target — else the connector's own note.
        def association_definition(ea_connector)
          [ea_connector.destrolenote, ea_connector.notes].each do |note|
            next if note.nil? || note.strip.empty?

            return normalize_note(note)
          end
          nil
        end

        # Find object by ID
        # @param object_id [Integer] Object ID
        # @return [EaObject, nil] EA object or nil if not found
        def find_object(object_id)
          return nil if object_id.nil?

          database.find_object(object_id)
        end
      end
    end
  end
end
