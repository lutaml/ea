# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      class ClassTransformer < BaseTransformer
        def transform(ea_object)
          return nil if ea_object.nil?
          return nil unless transformable?(ea_object)

          fields = basic_fields(ea_object)
          fields.merge!(feature_fields(ea_object))
          fields.merge!(relationship_fields(ea_object))
          Lutaml::Uml::UmlClass.instantiate(fields)
        end

        private

        def transformable?(ea_object)
          ea_object.uml_class? || ea_object.interface?
        end

        def basic_fields(ea_object)
          fields = {
            name: ea_object.name,
            xmi_id: normalize_guid_to_xmi_format(ea_object.ea_guid, "EAID"),
            is_abstract: ea_object.abstract?,
            type: "Class",
            visibility: map_visibility(ea_object.visibility)
          }
          stereotypes = build_stereotypes(ea_object)
          fields[:stereotype] = stereotypes unless stereotypes.empty?
          fields[:definition] = normalize_note(ea_object.note) unless ea_object.note.nil? || ea_object.note.empty?
          fields
        end

        def feature_fields(ea_object)
          tagged = load_tagged_values(ea_object.ea_guid)
          tagged += load_object_properties(ea_object.ea_object_id)
          {
            attributes: load_class_attributes(ea_object),
            operations: load_operations(ea_object.ea_object_id),
            constraints: load_constraints(ea_object.ea_object_id),
            tagged_values: tagged
          }
        end

        # A class's own attributes plus its association-role property
        # rows, which EA's XMI export writes as ownedAttributes and the
        # drop's `owned_attributes` exposes.
        def load_class_attributes(ea_object)
          gen_builder = GeneralizationBuilder.new(database)
          assoc_builder = AssociationBuilder.new(database)
          attrs = load_attributes(ea_object.ea_object_id)
          assoc_attrs = gen_builder.convert_to_top_element_attributes(
            assoc_builder.load_association_attributes(ea_object.ea_object_id)
          )
          attrs + assoc_attrs
        end

        # A class's relationships: the generalization its table reads the
        # superclass chain through, and its association rows — the roles
        # it navigates, then one row per superclass it generalizes, as
        # the XMI route lays them. The inheritance rows ride among the
        # associations because that is where the templates filter
        # `member_end_type == "inheritance"` from.
        def relationship_fields(ea_object)
          gen_builder = GeneralizationBuilder.new(database)
          assoc_builder = AssociationBuilder.new(database)

          {
            generalization: gen_builder.load_generalization(
              ea_object.ea_object_id
            ),
            association_generalization: gen_builder
                                        .load_association_generalizations(ea_object.ea_object_id),
            associations: assoc_builder.load_class_associations(
              ea_object.ea_object_id, ea_object.ea_guid
            ) + gen_builder.load_inheritance_associations(ea_object.ea_object_id)
          }
        end

        def build_stereotypes(ea_object)
          stereotypes = []
          add_direct_stereotype(stereotypes, ea_object)
          add_xref_stereotype(stereotypes, ea_object)
          add_interface_stereotype(stereotypes, ea_object)

          stereotypes
        end

        def add_direct_stereotype(stereotypes, ea_object)
          return unless ea_object.stereotype && !ea_object.stereotype.empty?

          stereotypes << ea_object.stereotype
        end

        def add_xref_stereotype(stereotypes, ea_object)
          xref_stereotype = StereotypeLoader.new(database)
                                            .load_from_xref(ea_object.ea_guid)
          return unless xref_stereotype && !stereotypes.include?(xref_stereotype)

          stereotypes << xref_stereotype
        end

        def add_interface_stereotype(stereotypes, ea_object)
          return unless ea_object.interface? && !stereotypes.include?("interface")

          stereotypes << "interface"
        end
      end
    end
  end
end
