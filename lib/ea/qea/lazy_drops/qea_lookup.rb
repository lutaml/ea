# frozen_string_literal: true

module Ea
  module Qea
    module LazyDrops
      # LookupService-compatible cross-reference facade over the
      # Ea::Qea::Database indexes. Answers the methods the
      # Xmi-model-shaped Liquid drops call on options[:lookup], using
      # the database's own rows instead of a Sparx document graph.
      class QeaLookup
        # Read-only connector reference exposing the surface
        # ConnectorDrop and SourceTargetDrop consume, in the shape an EA
        # export gives its `<connector>` entries: the connector's EA type,
        # its note, and each of its ends.
        ConnectorRef = Struct.new(:idref, :name, :documentation, :properties,
                                  :source, :target, keyword_init: true)

        # `<properties ea_type="..." direction="..."/>`
        Properties = Struct.new(:ea_type, :direction, keyword_init: true)

        # `<model ea_localid="..." type="..." name="..."/>`: the element an
        # end points at.
        Model = Struct.new(:ea_localid, :type, :name, keyword_init: true)

        # `<role name="..."/>`: the end's own role; an end EA names by
        # its element alone carries none.
        Role = Struct.new(:name, keyword_init: true)

        # `<type multiplicity="..." aggregation="..."/>`: an end's bounds
        # as EA writes them, and its aggregation.
        EndType = Struct.new(:multiplicity, :aggregation, keyword_init: true)

        Documentation = Struct.new(:value, keyword_init: true)

        # One end of a connector — the export's `<source>`/`<target>`
        # element.
        Endpoint = Struct.new(:idref, :model, :role, :type, :documentation,
                              keyword_init: true)

        # What t_connector says about one of its ends. The row id is
        # `ea_object_id`: a Struct member named `object_id` would shadow
        # Object#object_id.
        EndValues = Struct.new(:ea_object_id, :role, :multiplicity,
                               :aggregate_flag, :note, keyword_init: true)

        # Read-only dependency reference exposing the name/client/
        # supplier surface DependencyDrop consumes.
        DependencyRef = Struct.new(:name, :client, :supplier, keyword_init: true)

        # Chain-iterable package reference for KlassDrop#absolute_path:
        # each hop exposes the id the next hop resolves plus the name
        # the path accumulates, mirroring the Sparx packaged-element
        # wrapper the XMI-shaped LookupService returns.
        ParentElement = Struct.new(:id, :name, keyword_init: true)

        def initialize(database)
          @database = database
          @names = nil
          @connectors_by_xmi_id = nil
        end

        # xmi_id -> element name, the id_name_map equivalent.
        def id_name_mapping
          names
        end

        def lookup_entity_name(xmi_id)
          names[xmi_id]
        end

        # The package directly containing the element, as a
        # chain-iterable reference: KlassDrop#absolute_path feeds the
        # returned id back in to walk the full package ancestry.
        def find_upper_level_packaged_element(klass_id)
          package = parent_package_of(klass_id)
          return nil unless package&.ea_guid

          ParentElement.new(
            id: Ea::GuidFormat.ea_guid_to_xmi_id(package.ea_guid,
                                                 prefix: "EAPK"),
            name: package.name
          )
        end

        def find_packaged_element_by_id(_id)
          nil
        end

        def get_ns_by_xmi_id(xmi_id)
          object = object_by_xmi_id(xmi_id)
          return object_package_name(object) if object

          package = package_by_xmi_id(xmi_id)
          parent_name_for(package)
        end

        def get_package_name(package)
          package&.name
        end

        def parent_package_of(id)
          object = object_by_xmi_id(id)
          if object
            database.find_package(object.package_id)
          else
            package = package_by_xmi_id(id)
            package && database.find_package(package.parent_id)
          end
        end

        # Sparx-shaped connector reference for the drop surface: what an
        # export's `<connector>` entry carries, read off the t_connector
        # row and the two elements it joins.
        def fetch_connector(link_id)
          conn = connector_by_xmi_id(link_id)
          return nil unless conn

          ConnectorRef.new(
            idref: link_id,
            name: conn.name,
            documentation: documentation(conn.notes),
            properties: Properties.new(ea_type: conn.connector_type,
                                      direction: conn.direction),
            source: endpoint(conn, :source),
            target: endpoint(conn, :target)
          )
        end

        # The connector's own note — the fallback definition of a role.
        def lookup_assoc_def(association)
          conn = connector_by_xmi_id(association)
          conn ? note_text(conn.notes) : nil
        end

        def lookup_connector_def_by_associationclass(_association)
          nil
        end

        # The note of one of a connector's ends, `source` or `target` —
        # the role's own definition, which the association readers take
        # ahead of the connector's note.
        def fetch_definition_node_value(link_id, node_name)
          side = END_FOR.fetch(node_name.to_s, nil)
          return nil unless side

          conn = connector_by_xmi_id(link_id)
          conn ? note_text(role_note(conn, side)) : nil
        end

        # Dependency connectors whose supplier (end) or client (start)
        # resolves to the given element xmi id.
        def select_dependencies_by_supplier(supplier_id)
          dependencies.select { |dep| dep.supplier == supplier_id }
        end

        def select_dependencies_by_client(client_id)
          dependencies.select { |dep| dep.client == client_id }
        end

        # The parent (general) name behind a generalization link:
        # the generalization connector's end object name.
        def find_subtype_of_from_generalization(id)
          conn = connector_by_xmi_id(id)
          return nil unless conn&.generalization?

          parent = @database.find_object(conn.end_object_id)
          parent&.name
        end

        def find_subtype_of_from_owned_attribute_type(_id)
          nil
        end

        # Stereotype lookups read the object's stored stereotype.
        def doc_node_attribute_value(node_id, attr_name)
          return nil unless attr_name.to_s == "stereotype"

          object = object_by_xmi_id(node_id)
          object&.stereotype
        end

        def lookup_attribute_documentation(_xmi_id)
          nil
        end

        # The XMI-path links graph has no QEA equivalent.
        def find_matched_element(_xmi_id)
          nil
        end

        def xmi_root_model
          nil
        end

        def xmi_index
          self
        end

        def object_by_xmi_id(xmi_id)
          database.find_object_by_guid(Ea::GuidFormat.xmi_id_to_ea_guid(xmi_id))
        end

        private

        # The connector end each definition node names.
        END_FOR = { "source" => :source, "target" => :target }.freeze

        attr_reader :database

        def names
          @names ||= begin
            map = {}
            database.objects.all.each do |object|
              next unless object.ea_guid

              map[Ea::GuidFormat.ea_guid_to_xmi_id(object.ea_guid)] = object.name
            end
            database.packages.each do |package|
              next unless package.ea_guid

              map[Ea::GuidFormat.ea_guid_to_xmi_id(package.ea_guid,
                                                   prefix: "EAPK")] = package.name
            end
            map
          end
        end

        def package_by_xmi_id(xmi_id)
          database.packages.find do |package|
            package.ea_guid &&
              Ea::GuidFormat.ea_guid_to_xmi_id(package.ea_guid,
                                               prefix: "EAPK") == xmi_id
          end
        end

        # One connector per xmi id: every drop that renders a role or an
        # inheritance asks for its connector, so the rows are indexed
        # once instead of scanned per question.
        def connectors_by_xmi_id
          @connectors_by_xmi_id ||= database.connectors.each_with_object({}) do |conn, index|
            next unless conn.ea_guid

            index[Ea::GuidFormat.ea_guid_to_xmi_id(conn.ea_guid)] = conn
          end
        end

        def connector_by_xmi_id(xmi_id)
          connectors_by_xmi_id[xmi_id]
        end

        def dependencies
          @dependencies ||= database.connectors
                                   .select { |c| c.connector_type == "Dependency" }
                                   .map do |conn|
                                     DependencyRef.new(
                                       name: conn.name,
                                       client: endpoint(conn, :source)&.idref,
                                       supplier: endpoint(conn, :target)&.idref
                                     )
                                   end
        end

        # One end of a connector as its `<source>`/`<target>` element
        # carries it: the element it points at, its role, its bounds and
        # aggregation, and its own note. An end EA leaves bare carries no
        # role name, no multiplicity and no note.
        def endpoint(conn, side)
          values = end_values(conn, side)
          object = database.find_object(values.ea_object_id)
          return nil unless object&.ea_guid

          Endpoint.new(
            idref: Ea::GuidFormat.ea_guid_to_xmi_id(object.ea_guid),
            model: Model.new(ea_localid: object.ea_object_id,
                             type: object.object_type,
                             name: object.name),
            role: Role.new(name: present(values.role)),
            type: EndType.new(
              multiplicity: present(values.multiplicity),
              aggregation: end_aggregation(values.aggregate_flag)
            ),
            documentation: documentation(values.note)
          )
        end

        # The row's columns for one end: the source end's are prefixed
        # `source`, the destination end's `dest`.
        def end_values(conn, side)
          if side == :source
            EndValues.new(ea_object_id: conn.start_object_id,
                          role: conn.sourcerole,
                          multiplicity: conn.sourcecard,
                          aggregate_flag: conn.sourceisaggregate,
                          note: conn.sourcerolenote)
          else
            EndValues.new(ea_object_id: conn.end_object_id,
                          role: conn.destrole,
                          multiplicity: conn.destcard,
                          aggregate_flag: conn.destisaggregate,
                          note: conn.destrolenote)
          end
        end

        def role_note(conn, side)
          end_values(conn, side).note
        end

        # EA's aggregate flag: 0 none, 1 shared, 2 composite — the value
        # an export writes on the end, never omitted there.
        def end_aggregation(flag)
          Ea::Transformers::QeaToXmi::Visibility.aggregation_from_containment(flag) ||
            "none"
        end

        def present(text)
          return nil if text.nil? || text.strip.empty?

          text
        end

        def object_package_name(object)
          package = database.find_package(object.package_id)
          package&.name
        end

        def parent_name_for(package)
          return nil unless package

          parent = database.find_package(package.parent_id)
          parent&.name
        end

        # A note as the export's `<documentation value="..."/>` carries
        # it; a blank one is the empty element, which reads as no value.
        def documentation(notes)
          value = note_text(notes)
          value && !value.empty? ? Documentation.new(value: value) : nil
        end

        # A note through the QEA note rule, so both routes agree on it.
        def note_text(notes)
          Ea::Qea::Rules::NoteText.normalize(notes)
        end
      end
    end
  end
end
