# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      class GeneralizationBuilder < BaseTransformer
        def load_generalization(object_id, visited = Set.new, is_leaf = true) # rubocop:disable Style/OptionalBooleanParameter
          return nil if object_id.nil?
          return nil if circular_inheritance?(object_id, visited)

          visited = visited.dup.add(object_id)

          current_obj = find_object_by_id(object_id)
          return nil unless current_obj

          generalization = build_generalization(object_id, current_obj)
          return nil unless generalization

          populate_generalization_attrs(generalization, object_id)
          populate_parent_generalization(generalization,
                                         ea_connector_for(object_id), visited)

          collect_inherited_properties(generalization) if is_leaf && generalization.has_general

          generalization
        end

        def circular_inheritance?(object_id, visited)
          return false unless visited.include?(object_id)

          warn "Circular inheritance detected for object_id #{object_id}, " \
               "stopping recursion"
          true
        end

        def load_association_generalizations(object_id)
          return [] if object_id.nil?

          gen_connectors = generalization_connectors_from(object_id)

          gen_connectors.filter_map do |ea_connector|
            build_assoc_generalization(ea_connector)
          end
        end

        # A class's rows for the superclasses it generalizes: the
        # templates read them off `associations` as
        # `member_end_type == "inheritance"` and link each target through
        # `member_end_xmi_id`, as the XMI route lays them for the export's
        # `<Generalization>` link entries. Only the outgoing ones are the
        # class's to lay — a superclass names none of its subclasses.
        # @param object_id [Integer] Object ID
        # @return [Array<Lutaml::Uml::Association>]
        def load_inheritance_associations(object_id)
          return [] if object_id.nil?

          generalization_connectors_from(object_id).filter_map do |ea_connector|
            build_inheritance_association(ea_connector)
          end
        end

        def convert_to_general_attributes(attributes)
          attributes.map { |attr| to_general_attribute(attr) }
        end

        def convert_to_top_element_attributes(attributes)
          attributes.map { |attr| to_top_element_attribute(attr) }
        end

        def to_general_attribute(attr)
          Ea::Rules::GeneralAttributeMapping.build(
            id: attr.id,
            name: attr.name,
            type: attr.type,
            xmi_id: attr.xmi_id,
            cardinality: attr.cardinality,
            definition: attr.definition,
            association: attr.association,
            type_ns: attr.type_ns,
            is_derived: attr.is_derived
          )
        end

        def to_top_element_attribute(attr)
          Lutaml::Uml::TopElementAttribute.instantiate(
            **base_attr_hash(attr),
            is_derived: attr.is_derived == true
          )
        end

        def base_attr_hash(attr)
          {
            id: attr.id,
            name: attr.name,
            type: attr.type,
            xmi_id: attr.xmi_id,
            cardinality: attr.cardinality,
            definition: attr.definition&.strip,
            association: attr.association,
            type_ns: attr.type_ns
          }
        end

        private

        def tag_ancestor_attributes(gen, level)
          [gen.general_attributes, gen.attributes].each do |attr_list|
            attr_list&.each do |attr|
              attr.upper_klass = gen.general_upper_klass
              attr.level = level
            end
          end
        end

        def collect_ancestor_attrs(gen, level, inherited_props,
                                   inherited_assoc_props)
          gen.attributes.reverse_each do |attr|
            inherited_attr = attr.dup
            inherited_attr.upper_klass = gen.general_upper_klass
            inherited_attr.gen_name = gen.general_name
            inherited_attr.level = level

            if attr.has_association
              inherited_assoc_props << inherited_attr
            else
              inherited_props << inherited_attr
            end
          end
        end

        def build_assoc_generalization(ea_connector)
          parent_obj = find_object_by_id(ea_connector.end_object_id)
          return nil unless parent_obj

          Lutaml::Uml::AssociationGeneralization.instantiate(
            id: normalize_guid_to_xmi_format(ea_connector.ea_guid, "EAID"),
            type: "uml:Generalization",
            general: normalize_guid_to_xmi_format(parent_obj.ea_guid,
                                                  "EAID")
          )
        end

        # The row a subclass lays for a superclass. A generalization is no
        # association end — it has no role of its own and carries no
        # bounds — so the row holds the superclass and nothing else.
        def build_inheritance_association(ea_connector)
          parent_obj = find_object_by_id(ea_connector.end_object_id)
          owner_obj = find_object_by_id(ea_connector.start_object_id)
          return nil unless parent_obj && owner_obj

          Lutaml::Uml::Association.instantiate(
            xmi_id: normalize_guid_to_xmi_format(ea_connector.ea_guid, "EAID"),
            member_end: parent_obj.name,
            member_end_type: "inheritance",
            member_end_xmi_id: normalize_guid_to_xmi_format(parent_obj.ea_guid,
                                                            "EAID"),
            owner_end: owner_obj.name,
            owner_end_xmi_id: normalize_guid_to_xmi_format(owner_obj.ea_guid,
                                                           "EAID")
          )
        end

        # The generalization connectors whose child (start) is the object.
        def generalization_connectors_from(object_id)
          Ea::Qea::Rules::Generalization.connectors_from(
            object_id, database.connectors_for_object(object_id)
          )
        end

        def build_generalization(object_id, current_obj)
          ea_connector = ea_connector_for(object_id)
          gen_transformer = GeneralizationTransformer.new(database)
          if ea_connector.nil?
            gen_transformer.transform(nil, current_obj)
          else
            gen_transformer.transform(ea_connector, current_obj)
          end
        end

        def ea_connector_for(object_id)
          Ea::Qea::Rules::Generalization.connector_for(
            object_id, database.connectors_for_object(object_id)
          )
        end

        def populate_generalization_attrs(generalization, object_id)
          general_attrs = build_general_attrs(object_id)
          apply_namespace_to_attrs(general_attrs, generalization)

          # Keep the model's attribute order: the attributes load in the
          # EA position order (BaseTransformer#load_attributes sorts by
          # Pos), which is the order the XMI export serializes and the
          # klass-table templates were authored against. A name sort here
          # reorders every inherited section alphabetically.
          generalization.general_attributes = general_attrs

          generalization.attributes = transform_general_attributes(
            generalization
          )

          generalization.owned_props = generalization.attributes
                                                     .reject(&:has_association)
          generalization.assoc_props = generalization.attributes
                                                     .select(&:has_association)
        end

        def build_general_attrs(object_id)
          current_attrs = load_attributes(object_id)
          current_assoc_attrs = AssociationBuilder.new(database)
                                                  .load_association_attributes(object_id)
          convert_to_general_attributes(current_attrs + current_assoc_attrs)
        end

        def apply_namespace_to_attrs(general_attrs, generalization)
          upper_klass = generalization.general_upper_klass
          general_attrs.each do |attr|
            attr.gen_name = generalization.general_name
            attr.name_ns = Ea::Rules::Namespacing.resolve_name_ns(
              attr.type_ns, upper_klass
            )
          end
        end

        def populate_parent_generalization(generalization, ea_connector,
                                           visited)
          parent_object_id = ea_connector&.end_object_id
          return unless parent_object_id

          parent_gen = load_generalization(parent_object_id, visited, false)
          return unless parent_gen

          generalization.general = parent_gen
          generalization.has_general = true
        end

        def transform_general_attributes(generalization)
          upper_klass = generalization.general_upper_klass
          gen_name = generalization.general_name

          generalization.general_attributes.map do |attr|
            transformed = attr.dup
            transformed.name_ns = Ea::Rules::Namespacing.resolve_name_ns(
              attr.type_ns, upper_klass
            )
            transformed.gen_name = gen_name
            transformed.name = "" if transformed.name.nil?
            transformed
          end
        end

        def collect_inherited_properties(generalization)
          inherited_props = []
          inherited_assoc_props = []
          level = 0

          current_gen = generalization.general
          while current_gen
            tag_ancestor_attributes(current_gen, level)
            collect_ancestor_attrs(current_gen, level, inherited_props,
                                   inherited_assoc_props)

            level += 1
            current_gen = current_gen.general
          end

          generalization.inherited_props = inherited_props.reverse
          generalization.inherited_assoc_props = inherited_assoc_props.reverse
        end
      end
    end
  end
end
