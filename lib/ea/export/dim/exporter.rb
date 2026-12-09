# frozen_string_literal: true

require "json"

module Ea
  module Export
    module Dim
      # Exports an Ea::Model::Document to a Diagram Interchange Model
      # (DIM) 0.1 document — the graph the Etassia engine lays out and
      # draws — following the formation of Lutaml::Xsd::DimExporter
      # (lutaml/lutaml-xsd#285). The formation decision: one node per
      # class-like classifier with its attributes and operations as
      # member blocks and its stereotypes as stereotype blocks;
      # generalization and realization as generalization edges; an
      # association as an association edge carrying its two end texts
      # as edge labels. Notation is "uml-class". The emitter sets no
      # positions; the engine computes them.
      #
      # Recorded losses (v0.1): dependencies are not drawn; edges whose
      # endpoints are outside the class-like node set (e.g. to
      # primitive types) are dropped, mirroring the XSD exporter's
      # every-edge-targets-a-node discipline.
      class Exporter
        DIM_VERSION = "0.1"
        NOTATION = "uml-class"
        WIDTH = 220

        CLASS_LIKE_KINDS = %w[class interface data_type enumeration].freeze

        VISIBILITY_SIGILS = {
          "public" => "+",
          "protected" => "#",
          "private" => "-",
          "package" => "~"
        }.freeze

        def initialize(document)
          @document = document
          @by_id = document.classifiers.to_h { |c| [c.id, c] }
        end

        # The DIM document as a Hash conforming to dim-0.1.schema.json.
        def export
          {
            "dim" => DIM_VERSION,
            "notation" => NOTATION,
            "graph" => {
              "id" => graph_id,
              "layoutOptions" => {
                "elk.algorithm" => "layered",
                "elk.direction" => "DOWN"
              },
              "children" => nodes,
              "edges" => edges
            }
          }
        end

        # The document as JSON, ready for Etassia::Native.render_dim.
        def export_json
          JSON.pretty_generate(export)
        end

        private

        def graph_id
          root = @document.packages.find { |package| package.parent_id.nil? }
          "model-#{root&.name || "anonymous"}"
        end

        def class_like
          @class_like ||= @document.classifiers.select do |classifier|
            CLASS_LIKE_KINDS.include?(classifier.model_kind)
          end
        end

        def nodes
          class_like.map do |classifier|
            content = [label(classifier.name, "title")]
            content.concat(stereotype_blocks(classifier))
            content.concat(member_blocks(classifier))
            {
              "id" => "classifier-#{classifier.id}",
              "width" => WIDTH,
              "height" => 24 + (22 * content.length),
              "content" => content
            }
          end
        end

        def stereotype_blocks(classifier)
          classifier.stereotype_refs.map { |name| label("<< #{name} >>", "stereotype") }
        end

        def member_blocks(classifier)
          classifier.properties.map { |property| label(property_text(property), "member") } +
            classifier.operations.map { |operation| label(operation_text(operation), "member") }
        end

        def property_text(property)
          sigil = VISIBILITY_SIGILS.fetch(property.visibility, "+")
          derived = property.is_derived ? "/" : ""
          type = type_text(property)
          "#{sigil}#{derived}#{property.name}: #{type}#{bounds_text(property)}"
        end

        def type_text(property)
          return property.type_name if property.type_name && !property.type_name.empty?

          type = property.type_ref && @by_id[property.type_ref]
          type&.name || "anonymous"
        end

        def bounds_text(property)
          return " [#{property.multiplicity_raw}]" if property.multiplicity_raw
          return "" if property.multiplicity_lower.nil? && property.multiplicity_upper.nil?

          " [#{property.multiplicity_lower}..#{property.multiplicity_upper}]"
        end

        def operation_text(operation)
          sigil = VISIBILITY_SIGILS.fetch(operation.visibility, "+")
          params = operation.parameters.map do |parameter|
            parameter.type_name ? "#{parameter.name}: #{parameter.type_name}" : parameter.name
          end.join(", ")
          suffix = operation.return_type_name ? ": #{operation.return_type_name}" : ""
          abstract = operation.is_abstract ? " {abstract}" : ""
          "#{sigil}#{operation.name}(#{params})#{suffix}#{abstract}"
        end

        def edges
          node_ids = nodes.map { |node| node["id"] }
          generalization_edges(node_ids) + realization_edges(node_ids) +
            association_edges(node_ids)
        end

        def generalization_edges(node_ids)
          @document.relationships.filter_map do |relationship|
            next unless relationship.is_a?(Ea::Model::Generalization)

            source = "classifier-#{relationship.specific_id}"
            target = "classifier-#{relationship.general_id}"
            next unless node_ids.include?(source) && node_ids.include?(target)

            edge("generalization-#{relationship.id}", source, target,
                 "generalization")
          end
        end

        def realization_edges(node_ids)
          @document.relationships.filter_map do |relationship|
            next unless relationship.is_a?(Ea::Model::Realization)

            source = "classifier-#{relationship.realizing_id}"
            target = "classifier-#{relationship.contract_id}"
            next unless node_ids.include?(source) && node_ids.include?(target)

            edge("realization-#{relationship.id}", source, target,
                 "generalization")
          end
        end

        def association_edges(node_ids)
          @document.relationships.filter_map do |relationship|
            next unless relationship.is_a?(Ea::Model::Association)

            source = "classifier-#{relationship.source_id}"
            target = "classifier-#{relationship.target_id}"
            next unless node_ids.include?(source) && node_ids.include?(target)

            edge = edge("association-#{relationship.id}", source, target,
                        "association")
            edge["labels"] = [
              end_text(relationship.source_role_name,
                       relationship.source_multiplicity_raw,
                       @by_id[relationship.source_id]),
              end_text(relationship.target_role_name,
                       relationship.target_multiplicity_raw,
                       @by_id[relationship.target_id])
            ]
            edge
          end
        end

        def end_text(role_name, multiplicity_raw, classifier)
          role = role_name && !role_name.empty? ? role_name : classifier&.name
          mult = multiplicity_raw && !multiplicity_raw.empty? ? " [#{multiplicity_raw}]" : ""
          [role, mult].compact.join
        end

        def edge(id, source, target, style)
          {
            "id" => id,
            "sources" => [source],
            "targets" => [target],
            "style" => style
          }
        end

        def label(text, role)
          { "kind" => "label", "text" => text, "role" => role }
        end
      end
    end
  end
end
