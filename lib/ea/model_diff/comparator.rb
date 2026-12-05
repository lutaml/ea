# frozen_string_literal: true

module Ea
  module ModelDiff
    # Joins two canonical documents on EA's element ids and describes
    # what differs per element. A project file and its export spell one
    # element's id differently (a bare GUID, an EAID_ xmi:id), so the
    # join is on the GUID behind the spelling; a rename is therefore a
    # change to one element, not a removal plus an addition.
    class Comparator
      PACKAGE_KIND = ->(_package) { "package" }
      CLASSIFIER_KIND = lambda(&:model_kind)
      INSTANCE_KIND = ->(_instance) { "instance" }
      RELATIONSHIP_KIND = lambda(&:relationship_kind)

      # @param old_document [Ea::Model::Document]
      # @param new_document [Ea::Model::Document]
      def initialize(old_document, new_document)
        @old = Side.new(old_document)
        @new = Side.new(new_document)
        @changes = []
      end

      # @return [Ea::ModelDiff::Report]
      def report(old_source:, new_source:)
        compare_packages
        compare_classifiers
        compare_instances
        compare_relationships
        Report.new(old_source: old_source, new_source: new_source,
                   changes: @changes)
      end

      private

      # ---- elements ---------------------------------------------------

      def compare_packages
        each_pair(@old.packages, @new.packages, PACKAGE_KIND) do |before, after|
          renamed_change(before, after, "package")
          moved_change(before, after, "package") do |side, package|
            side.parent_path_of(package)
          end
        end
      end

      # A project file renders an instance row as a simple class as well
      # as an instance specification; an export lists the specification
      # only. Both name the row by the same id, so a class that is an
      # instance on the other side is that instance, not a difference.
      def compare_classifiers
        each_pair(@old.classifiers - @old.instances_as_classifiers,
                  @new.classifiers - @new.instances_as_classifiers,
                  CLASSIFIER_KIND) do |before, after|
          kind = after.model_kind
          renamed_change(before, after, kind)
          moved_change(before, after, kind) { |side, classifier| side.path_of(classifier) }
          retyped_change(before, after)
          notes_change(before, after, kind)
          attributes_change(before, after, kind)
          parent_change(before, after, kind)
          connectors_change(before, after, kind)
        end
      end

      def compare_instances
        each_pair(@old.instance_specifications, @new.instance_specifications,
                  INSTANCE_KIND) do |before, after|
          renamed_change(before, after, "instance")
        end
      end

      # A relationship that names no end belongs to no element of the
      # model (EA emits such stubs for its diagram-level associations);
      # there is nothing to join it by, so it is not a difference.
      def compare_relationships
        each_pair(@old.relationships.select { |rel| rel.end_ids.any? },
                  @new.relationships.select { |rel| rel.end_ids.any? },
                  RELATIONSHIP_KIND) do |before, after|
          ends_change(before, after)
        end
      end

      # Records the added and removed elements, then yields each pair
      # present on both sides. +kind+ names an element's kind: the
      # collection being compared knows it, the element does not always.
      def each_pair(before_elements, after_elements, kind)
        before_by_key = before_elements.to_h { |element| [element_key(element), element] }
        after_by_key = after_elements.to_h { |element| [element_key(element), element] }
        (after_by_key.keys - before_by_key.keys).each do |key|
          added(after_by_key[key], kind)
        end
        (before_by_key.keys - after_by_key.keys).each do |key|
          removed(before_by_key[key], kind)
        end
        (before_by_key.keys & after_by_key.keys).each do |key|
          yield before_by_key[key], after_by_key[key]
        end
      end

      def element_key(element)
        Ea::GuidFormat.id_key(element.id)
      end

      def key(id)
        Ea::GuidFormat.id_key(id)
      end

      # ---- one change each --------------------------------------------

      def added(element, kind)
        record("added", element, kind.call(element), nil, nil, nil)
      end

      def removed(element, kind)
        record("removed", element, kind.call(element), nil, nil, nil)
      end

      def renamed_change(before, after, kind)
        return if before.name == after.name

        record("renamed", after, kind, nil, before.name, after.name)
      end

      def moved_change(before, after, kind)
        old_place = yield @old, before
        new_place = yield @new, after
        return if old_place == new_place

        record("moved", after, kind, nil, old_place, new_place)
      end

      def retyped_change(before, after)
        return if before.model_kind == after.model_kind

        record("retyped", after, after.model_kind, nil, before.model_kind,
               after.model_kind)
      end

      def notes_change(before, after, kind)
        return if notes_of(before) == notes_of(after)

        record("notes", after, kind, nil, notes_of(before), notes_of(after))
      end

      def notes_of(element)
        element.annotations.map(&:body).compact.join("\n").strip
      end

      # Attribute differences are named by what happened to each
      # attribute; the order of the surviving ones is a change of its own.
      def attributes_change(before, after, kind)
        old_rows = attribute_rows(before)
        new_rows = attribute_rows(after)
        return if old_rows == new_rows

        record("attributes", after, kind, attribute_detail(old_rows, new_rows),
               nil, nil)
      end

      # Navigable association ends are connectors, compared separately;
      # the rest is ordered by EA's attribute rule, as an export may
      # list a positioned attribute out of place.
      def attribute_rows(classifier)
        classifier.properties.reject(&:association_id)
                  .each_with_index
                  .sort_by { |property, index| Ea::Rules::AttributeOrder.property_key(property, index) }
                  .map do |property, _index|
          [property.name, property.type_name,
           property.multiplicity_lower, property.multiplicity_upper]
        end
      end

      def attribute_detail(old_rows, new_rows)
        old_by_name = old_rows.to_h { |row| [row[0], row] }
        new_by_name = new_rows.to_h { |row| [row[0], row] }
        kept = old_rows.map(&:first) & new_rows.map(&:first)
        parts = (new_rows.map(&:first) - kept).map { |name| "+#{name}" }
        parts += (old_rows.map(&:first) - kept).map { |name| "-#{name}" }
        kept.each do |name|
          next if old_by_name[name] == new_by_name[name]

          parts << "#{name}: #{format_row(old_by_name[name])} -> #{format_row(new_by_name[name])}"
        end
        old_order = old_rows.map(&:first) & kept
        new_order = new_rows.map(&:first) & kept
        parts << "order: #{old_order.join(", ")} -> #{new_order.join(", ")}" if old_order != new_order
        parts.join("; ")
      end

      def format_row(row)
        bounds = [row[2], row[3]].compact.map { |bound| bound == -1 ? "*" : bound }
                                 .join("..")
        [row[1], bounds].reject { |part| part.nil? || part.empty? }.join(" ")
      end

      # The parents of a classifier are the generals of the
      # generalizations it is the specific end of.
      def parent_change(before, after, kind)
        old_parents = parents_of(@old, element_key(before))
        new_parents = parents_of(@new, element_key(after))
        return if old_parents == new_parents

        record("parent", after, kind, nil, old_parents.join(", "),
               new_parents.join(", "))
      end

      def parents_of(side, classifier_key)
        side.relationships
            .select { |rel| rel.relationship_kind == "generalization" && key(rel.specific_id) == classifier_key }
            .map { |rel| side.name(rel.general_id) }
            .sort
      end

      # The connectors touching an element, by kind and by the element
      # at the other end.
      # A connector of an element is matched by the relationship's
      # identity and its other end (both by key, as the two sides spell
      # ids differently), so a re-pointed connector is one lost and one
      # gained; it is described by the other end's name and the id as
      # that side spells it.
      def connectors_change(before, after, kind)
        old_connectors = connectors_of(@old, element_key(before))
        new_connectors = connectors_of(@new, element_key(after))
        return if old_connectors.keys.sort == new_connectors.keys.sort

        detail = (new_connectors.keys - old_connectors.keys)
                 .map { |connector_key| "+#{new_connectors[connector_key]}" }
        detail += (old_connectors.keys - new_connectors.keys)
                  .map { |connector_key| "-#{old_connectors[connector_key]}" }
        record("connectors", after, kind, detail.join("; "), nil, nil)
      end

      # @return [Hash<String, String>] relationship key => description
      def connectors_of(side, element_key)
        side.relationships.filter_map do |relationship|
          ends = relationship.end_ids
          next unless ends.any? { |id| key(id) == element_key }

          other = ends.find { |id| key(id) != element_key } || ends.first
          ["#{key(relationship.id)}|#{key(other)}",
           "#{relationship.relationship_kind} #{side.name(other)} " \
           "[#{relationship.id}]"]
        end.to_h
      end

      def ends_change(before, after)
        old_ends = before.end_ids.map { |id| @old.name(id) }
        new_ends = after.end_ids.map { |id| @new.name(id) }
        return if old_ends == new_ends

        record("connectors", after, after.relationship_kind, "ends changed",
               old_ends.join(" -> "), new_ends.join(" -> "))
      end

      def record(kind, element, element_kind, detail, before, after)
        @changes << Change.new(
          kind: kind, element_kind: element_kind, element_id: element.id,
          element_name: element.name, detail: detail, before: before,
          after: after
        )
      end

      # What a comparison needs of one document: names and package
      # paths by element key.
      class Side
        attr_reader :packages, :classifiers, :relationships,
                    :instance_specifications

        def initialize(document)
          @packages = document.packages
          @classifiers = document.classifiers
          @relationships = document.relationships
          @instance_specifications = document.instance_specifications
          @names = element_names
          @paths = document.package_paths
                           .transform_keys { |id| Ea::GuidFormat.id_key(id) }
        end

        def name(id)
          @names[Ea::GuidFormat.id_key(id)] || id
        end

        # Classifiers an adapter also lists as instance specifications.
        def instances_as_classifiers
          keys = instance_specifications
                 .to_h { |instance| [Ea::GuidFormat.id_key(instance.id), true] }
          classifiers.select { |classifier| keys[Ea::GuidFormat.id_key(classifier.id)] }
        end

        def path_of(classifier)
          @paths[Ea::GuidFormat.id_key(classifier.package_id)] || classifier.package_name
        end

        def parent_path_of(package)
          @paths[Ea::GuidFormat.id_key(package.parent_id)] || package.parent_id
        end

        private

        def element_names
          (@classifiers + @packages + @instance_specifications)
            .to_h { |element| [Ea::GuidFormat.id_key(element.id), element.name] }
        end
      end
    end
  end
end
