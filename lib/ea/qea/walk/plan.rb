# frozen_string_literal: true

module Ea
  module Qea
    module Walk
      # The ordered, adoption-filtered walk inventory of a QEA database:
      # which packages export, in what order; which classifiers each
      # package emits (and which parents adopt as nested children); the
      # package-level relationships; the association ends anchored at
      # each classifier. Output shapers (the QEA→XMI transformer, the
      # UML factory) consume this instead of each re-deriving the
      # decisions from the tables — one walk, one set of decisions.
      #
      # The plan carries NO output shaping: rows and sides in, decisions
      # out. Id allocation, LI-counter ordering and element construction
      # stay with the shaper. It reads the {Ea::Qea::Database} directly,
      # so any consumer holding a loaded database can walk.
      class Plan
        # What each classifier kind emits, keyed by EaObject#transformer_type.
        # `:owned_attribute` — emits `<ownedAttribute>` (attributes get
        #   bound preallocation; enumerations emit literals instead).
        # `:nested_classifier` — can adopt children via ParentID.
        CLASSIFIER_CAPABILITIES = {
          class: %i[owned_attribute nested_classifier],
          signal: %i[owned_attribute nested_classifier],
          data_type: %i[owned_attribute],
          enumeration: [],
          instance: [],
          association_element: []
        }.freeze

        # Connector types emitted at package level (Association /
        # Dependency); Generalization and Realization emit inside the
        # classifier itself.
        PACKAGE_LEVEL_RELATIONSHIPS = {
          "Association" => :association,
          "Aggregation" => :association,
          "Composition" => :association,
          "Dependency" => :dependency,
          "Usage" => :dependency
        }.freeze

        NOTE_TYPES = %w[Note Text].freeze

        def initialize(database)
          @database = database
        end

        # Root packages in EA's tree order.
        def root_packages
          @database.packages
                   .select(&:root?)
                   .sort_by { |p| Ea::Rules::TreeOrder.key(p) }
        end

        # Sub-packages of a package, tree-position order.
        def subpackages(pkg)
          @database.child_packages_for(pkg.package_id)
                   .sort_by { |p| Ea::Rules::TreeOrder.key(p) }
        end

        # The classifiers a package emits, in EA's order: tree-position
        # order with ties by object id over the non-adopted objects
        # (adopted children emit nested under their parents), with the
        # children nobody adopted — a child can sort before its own
        # parent — after the ones with no parentid at all.
        def classifiers_in(pkg)
          top_level, orphaned = inventory_in(pkg)
                                .reject { |obj| adopted?(obj) }
                                .partition { |obj| obj.parentid.to_i.zero? }
          top_level + orphaned
        end

        # Everything in the package a shaper can build, in EA's order,
        # adopted children included — for shapers whose target model has
        # no nesting of its own (the UML factory flattens nesting to
        # package level) and for the adoption split itself.
        def inventory_in(pkg)
          buildable_objects_in(pkg)
        end

        # Children nested under a classifier via t_object.ParentID.
        # Level-1 order in EA's reference is descending object id;
        # deeper levels don't match any column we've found.
        def nested_under(obj)
          @database.objects_in_package(obj.package_id)
                   .select { |o| o.parentid.to_i == obj.ea_object_id && adopted?(o) }
                   .sort_by { |o| [o.sort_position, -o.ea_object_id] }
        end

        # Package-level relationship connectors owned by the package,
        # deduplicated by connector id, in emission order: the package's
        # objects (Package objects included as sources — package-to-package
        # dependencies hang off them — but notes excluded) and the
        # connectors starting at each.
        def relationships_in(pkg)
          emitted = Set.new
          relationship_sources_in(pkg).flat_map do |obj|
            connectors_starting_at(obj.ea_object_id).filter_map do |conn|
              kind = PACKAGE_LEVEL_RELATIONSHIPS[conn.connector_type]
              next nil unless kind
              next nil unless emitted.add?(conn.connector_id)

              [kind, conn]
            end
          end
        end

        # Association ends anchored at a classifier — the destination
        # ends of connectors starting there and the source ends of
        # connectors ending there — ordered by connector GUID (ascending
        # string order; the only key that fits every tied case in the
        # reference exports).
        def anchored_ends(obj)
          @database.connectors_for_object(obj.ea_object_id)
                   .flat_map { |conn| anchored_end_sides(conn, obj.ea_object_id) }
                   .sort_by { |conn, side| [conn.ea_guid.to_s, side == :destination ? 0 : 1] }
        end

        # The association ends whose ROLE belongs to this classifier
        # (destination end for the connector's source object, source end
        # for its target object; a reflexive connector lists its
        # destination end once).
        def role_anchors(obj)
          @database.connectors_for_object(obj.ea_object_id).filter_map do |conn|
            side = role_anchor_side(conn, obj.ea_object_id)
            side && [conn, side]
          end
        end

        # Note objects in a package (they emit as owned comments).
        def notes_in(pkg)
          @database.objects_in_package(pkg.package_id).select { |o| note?(o) }
        end

        def note?(obj)
          NOTE_TYPES.include?(obj.object_type)
        end

        def package_object?(obj)
          obj.object_type == "Package"
        end

        def emits_attributes?(obj)
          capabilities_of(obj).include?(:owned_attribute)
        end

        def nests_classifiers?(obj)
          capabilities_of(obj).include?(:nested_classifier)
        end

        def capabilities_of(obj)
          CLASSIFIER_CAPABILITIES.fetch(obj.transformer_type, [])
        end

        private

        # Everything EA leaves at package level: an object stays here
        # unless a classifier in the same package actually adopts it as
        # a nestedClassifier. A child of an enumeration, of an
        # instance, of a type we don't build, of a parent in another
        # package, or of one that isn't there at all has no adopter.
        #
        # Adoption is decided from the package's own contents, never
        # from what the walk has emitted so far — a child can sort
        # before its own parent, and asking a set that the walk is
        # still filling would emit that child twice.
        def buildable_objects_in(pkg)
          @database.objects_in_package(pkg.package_id)
                   .reject { |o| note?(o) || package_object?(o) }
                   .sort_by { |o| [*Ea::Rules::TreeOrder.key(o), o.ea_object_id] }
        end

        def adopted?(obj)
          parent = nesting_parent_of(obj)
          !parent.nil? && !cyclic_ancestry?(obj)
        end

        # A parent adopts a child only if it is a nesting kind in the
        # same package AND the ParentID chain above the child actually
        # terminates. A corrupt model can point an object at itself or
        # round a cycle; leaving those adopted would drop them from the
        # export, since the parent that owes them an emission is never
        # reached.
        def nesting_parent_of(obj)
          parent_id = obj.parentid.to_i
          return nil unless parent_id.positive?

          parent = @database.find_object(parent_id)
          return nil unless parent && parent.package_id == obj.package_id
          return nil unless nests_classifiers?(parent)

          parent
        end

        def cyclic_ancestry?(obj)
          seen = Set[obj.ea_object_id]
          current = obj
          while (current = nesting_parent_of(current))
            return true unless seen.add?(current.ea_object_id)
          end
          false
        end

        def relationship_sources_in(pkg)
          @database.objects_in_package(pkg.package_id).reject { |o| note?(o) }
        end

        # Connectors whose start (source) object is this one — the walk
        # assigns a relationship connector to the package owning its
        # source.
        def connectors_starting_at(object_id)
          @database.connectors_for_object(object_id)
                   .select { |conn| conn.start_object_id == object_id }
        end

        def anchored_end_sides(conn, object_id)
          return [] unless PACKAGE_LEVEL_RELATIONSHIPS[conn.connector_type] == :association

          pairs = []
          pairs << [conn, :destination] if conn.start_object_id == object_id
          pairs << [conn, :source] if conn.end_object_id == object_id
          pairs
        end

        def role_anchor_side(conn, object_id)
          return unless PACKAGE_LEVEL_RELATIONSHIPS[conn.connector_type] == :association

          if conn.start_object_id == object_id
            :destination
          elsif conn.end_object_id == object_id
            :source
          end
        end
      end
    end
  end
end
