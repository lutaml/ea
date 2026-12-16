# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      class AssociationBuilder < BaseTransformer
        ASSOC_TYPES = %w[Association Aggregation Composition].freeze

        def load_class_associations(object_id, object_guid)
          return [] if object_id.nil?

          normalized_owner_xmi_id = normalize_guid_to_xmi_format(object_guid,
                                                                 "EAID")

          assoc_connectors = database.connectors_for_object(object_id)
                                     .select { |c| ASSOC_TYPES.include?(c.connector_type) }

          assoc_connectors.filter_map do |ea_connector|
            build_association(ea_connector, object_id, normalized_owner_xmi_id)
          end.sort_by { |assoc| assoc.xmi_id.to_s }
        end

        def load_association_attributes(object_id)
          return [] if object_id.nil?

          assoc_connectors = database.connectors_for_object(object_id)
                                     .select { |c| ASSOC_TYPES.include?(c.connector_type) }
          obj = find_object_by_id(object_id)
          obj_pkg_name = find_package_name(obj&.package_id)

          assoc_connectors.filter_map do |ea_connector|
            build_connector_attribute(ea_connector, object_id, obj,
                                      obj_pkg_name)
          end
        end

        def build_connector_attribute(ea_connector, object_id, obj,
                                      obj_pkg_name)
          if ea_connector.start_object_id == object_id
            build_end_attribute(ea_connector, obj, obj_pkg_name)
          elsif ea_connector.end_object_id == object_id
            build_start_attribute(ea_connector, obj, obj_pkg_name)
          end
        end

        def create_association_attribute(
          name:, type:, type_xmi_id:,
          association_xmi_id:, cardinality:, definition:,
          gen_name:, name_ns:, type_ns:, is_src: true
        )
          Lutaml::Uml::GeneralAttribute.instantiate(
            name: name,
            type: type,
            gen_name: gen_name,
            definition: definition,
            name_ns: name_ns,
            type_ns: type_ns,
            xmi_id: normalize_guid_to_xmi_format(type_xmi_id, "EAID"),
            association: normalize_guid_to_xmi_format(
              association_xmi_id, "EAID"
            ),
            has_association: true,
            id: normalize_guid_to_xmi_src_dst_format(
              association_xmi_id, "EAID", is_src
            ),
            cardinality: build_attribute_cardinality(cardinality)
          )
        end

        private

        # The bounds EA's XMI export writes on a classifier's
        # ownedAttribute for a role: a range as written, a bare value as
        # N..N, and a bare `*` as an upper-only `*` (0..*).
        def build_attribute_cardinality(cardinality_str)
          bounds = Ea::Qea::Rules::Cardinality.parse(cardinality_str)
          Lutaml::Uml::Cardinality.instantiate(
            min: bounds[:min], max: bounds[:max]
          )
        end

        # The role a class lists for an association is the one at the far
        # end — its own property, named by the connector's destination role
        # when the class is the source — as the data type route lists it
        # and as the XMI reader reads it off the classifier's property.
        # A connector without that role is not listed.
        def build_association(ea_connector, object_id, normalized_owner_xmi_id)
          is_start = ea_connector.start_object_id == object_id
          member_role = is_start ? ea_connector.destrole : ea_connector.sourcerole
          return nil if member_role.nil? || member_role.empty?

          owner_role = is_start ? ea_connector.sourcerole : ea_connector.destrole
          member_obj = resolve_member_object(ea_connector, is_start)
          return nil unless member_obj

          build_association_record(ea_connector, object_id,
                                   normalized_owner_xmi_id, owner_role,
                                   member_obj, member_role, is_start)
        end

        # A class's row for one of its roles. The row's bounds and
        # definition are the member end's own: the destination end when
        # the class is the connector's source, the source end otherwise.
        def build_association_record(ea_connector, object_id, owner_xmi_id,
                                     owner_role, member_obj, member_role, is_start)
          cardinality_str, role_note = member_end_values(ea_connector, is_start)
          member_obj_name = member_obj.name

          fields = {
            xmi_id: normalize_guid_to_xmi_format(ea_connector.ea_guid,
                                                 "EAID"),
            owner_end: find_object_by_id(object_id)&.name,
            owner_end_xmi_id: owner_xmi_id,
            owner_end_attribute_name: owner_role,
            member_end: member_obj_name,
            member_end_xmi_id: normalize_guid_to_xmi_format(
              member_obj.ea_guid, "EAID"
            ),
            member_end_attribute_name: member_role,
            member_end_type: ea_connector.connector_type&.downcase,
            member_end_cardinality: build_cardinality(cardinality_str)
          }
          fields[:name] = ea_connector.name unless ea_connector.name.nil? || ea_connector.name.empty?
          definition = association_definition(role_note, ea_connector.notes)
          fields[:definition] = definition if definition

          Lutaml::Uml::Association.instantiate(fields)
        end

        # The bounds and the role note of the end a row reads as its
        # member end.
        def member_end_values(ea_connector, is_start)
          if is_start
            [ea_connector.destcard, ea_connector.destrolenote]
          else
            [ea_connector.sourcecard, ea_connector.sourcerolenote]
          end
        end

        # A row's definition is the note of the role it names, which EA
        # lets a user write on the connector end; the connector's own note
        # stands in where the end carries none — the order the XMI route
        # reads them in.
        def association_definition(role_note, connector_note)
          note = [role_note, connector_note].find { |text| note_present?(text) }
          normalize_note(note) if note
        end

        def note_present?(text)
          !text.nil? && !text.strip.empty?
        end

        def resolve_member_object(ea_connector, is_start)
          peer_id = is_start ? ea_connector.end_object_id : ea_connector.start_object_id
          find_object_by_id(peer_id)
        end

        def build_end_attribute(ea_connector, obj, obj_pkg_name)
          return nil if ea_connector.destrole.nil? || ea_connector.destrole.empty?

          target_obj = find_object_by_id(ea_connector.end_object_id)
          return nil unless target_obj

          build_directional_attribute(
            role: ea_connector.destrole,
            peer_obj: target_obj,
            ea_connector: ea_connector,
            cardinality: ea_connector.destcard,
            obj: obj, obj_pkg_name: obj_pkg_name,
            is_src: false
          )
        end

        def build_start_attribute(ea_connector, obj, obj_pkg_name)
          return nil if ea_connector.sourcerole.nil? || ea_connector.sourcerole.empty?

          source_obj = find_object_by_id(ea_connector.start_object_id)
          return nil unless source_obj

          build_directional_attribute(
            role: ea_connector.sourcerole,
            peer_obj: source_obj,
            ea_connector: ea_connector,
            cardinality: ea_connector.sourcecard,
            obj: obj, obj_pkg_name: obj_pkg_name
          )
        end

        # A role's attribute row takes the connector's note as its
        # definition, as the XMI route reads a property's.
        def build_directional_attribute(role:, peer_obj:, ea_connector:,
                                        cardinality:, obj:, obj_pkg_name:,
                                        is_src: true)
          create_association_attribute(
            name: role,
            type: peer_obj.name,
            type_xmi_id: peer_obj.ea_guid,
            association_xmi_id: ea_connector.ea_guid,
            cardinality: cardinality,
            definition: normalize_note(ea_connector.notes),
            gen_name: obj.name,
            name_ns: obj_pkg_name,
            type_ns: find_package_name(peer_obj.package_id),
            is_src: is_src
          )
        end

        def find_package_name(package_id)
          return nil if package_id.nil?

          database.find_package(package_id)&.name
        end
      end
    end
  end
end
