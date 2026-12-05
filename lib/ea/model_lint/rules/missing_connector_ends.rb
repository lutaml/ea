# frozen_string_literal: true

module Ea
  module ModelLint
    module Rules
      # Connectors an end of which is missing from the model: the
      # relationship survives, what it pointed at did not.
      class MissingConnectorEnds < Base
        RULE = "missing_connector_ends"

        # A project file records an end whose row is missing as no id;
        # an export keeps the id it cannot resolve. Both are reported. A
        # relationship that names no end at all is one of EA's stubs
        # (a diagram-level association), not a broken connector.
        def findings
          @document.relationships.reject { |relationship| relationship.end_ids.empty? }
                   .flat_map do |relationship|
            end_attributes(relationship).flat_map do |attribute|
              end_id = relationship.public_send(attribute)
              next [] unless end_id.nil? || !model_ids.key?(Ea::GuidFormat.id_key(end_id))

              [finding(RULE, "error", relationship,
                       "#{relationship.relationship_kind} #{relationship.id} " \
                       "has no #{attribute.to_s.delete_suffix("_id")} in the " \
                       "model#{end_id ? " (#{end_id})" : ""}")]
            end
          end
        end

        private

        def end_attributes(relationship)
          Ea::Model::Relationship::END_ATTRIBUTES
            .fetch(relationship.relationship_kind, [])
        end

        # Keyed by identity, as a reference spells a package EAID_
        # where its own id is EAPK_.
        def model_ids
          @model_ids ||= (classifiers + packages + @document.instance_specifications)
                         .to_h { |element| [Ea::GuidFormat.id_key(element.id), true] }
        end
      end
    end
  end
end
