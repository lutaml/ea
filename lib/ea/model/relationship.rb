# frozen_string_literal: true

module Ea
  module Model
    # Abstract base for typed relationships between classifiers.
    # Concrete subclasses: Association, Generalization, Realization,
    # Dependency. The discriminator (`relationship_kind`) lets
    # consumers dispatch without `is_a?` ladders.
    class Relationship < Base
      # The id attributes that name each kind's ends, in the model's
      # own order: a lint, a diff or a drawing walks them the same way.
      END_ATTRIBUTES = {
        "association" => %i[source_id target_id],
        "generalization" => %i[specific_id general_id],
        "realization" => %i[realizing_id contract_id],
        "dependency" => %i[client_id supplier_id]
      }.freeze

      attribute :qualified_name, :string
      attribute :stereotype, :string
      attribute :relationship_kind, :string, default: -> { "relationship" }

      json do
        map "id", to: :id
        map "name", to: :name
        map "qualifiedName", to: :qualified_name
        map "stereotype", to: :stereotype
        map "relationshipKind", to: :relationship_kind, render_default: true
      end

      # @return [Array<String>] the ids of the ends this kind declares
      def end_ids
        END_ATTRIBUTES.fetch(relationship_kind, [])
                      .filter_map { |attribute| public_send(attribute) }
      end
    end
  end
end
