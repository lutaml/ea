# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      # Transforms EA ObjectConstraint to UML Constraint
      #
      # This transformer converts Enterprise Architect constraint definitions
      # (typically OCL constraints) to standard UML Constraint objects.
      #
      # @example Transform a constraint
      #   ea_constraint = Models::EaObjectConstraint.new(
      #     constraint_id: 1,
      #     ea_object_id: 4,
      #     constraint: "lengthOfList",
      #     notes: "inv: list-&gt;size() = 3",
      #     constraint_type: "OCL",
      #     weight: 0.0,
      #     status: "Approved"
      #   )
      #   transformer = ConstraintTransformer.new(database)
      #   uml_constraint = transformer.transform(ea_constraint)
      class ConstraintTransformer < BaseTransformer
        # Transform EA constraint to UML Constraint
        #
        # The `Constraint` column is the constraint's own name — an OCL
        # invariant's label — and its `Notes` the body, the OCL listing
        # itself. The table prints the label (`body`) ahead of the
        # listing (`definition`), the two fields EA's export writes as an
        # `<ownedRule>`'s name and body.
        #
        # @param ea_constraint [Models::EaObjectConstraint] EA constraint model
        # @return [Lutaml::Uml::Constraint, nil] UML constraint or nil
        def transform(ea_constraint)
          return nil unless ea_constraint

          fields = {
            name: constraint_name(ea_constraint),
            body: normalize_note(
              ea_constraint.constraint, decode_entities: true
            ),
            definition: normalize_note(
              ea_constraint.notes, decode_entities: true
            ),
            type: ea_constraint.constraint_type,
            weight: ea_constraint.weight&.to_s,
            status: ea_constraint.status
          }
          # Generate unique ID for the constraint
          fields[:xmi_id] = "constraint_#{ea_constraint.constraint_id}" if ea_constraint.constraint_id

          Lutaml::Uml::Constraint.instantiate(fields)
        end

        private

        # The constraint's name, which EA stores in its `Constraint`
        # column; a constraint without one is named by its id.
        #
        # @param ea_constraint [Models::EaObjectConstraint] EA constraint
        # @return [String, nil] Constraint name
        def constraint_name(ea_constraint)
          name = normalize_note(ea_constraint.constraint, decode_entities: true)
          return name if name && !name.empty?

          "constraint_#{ea_constraint.constraint_id}" if ea_constraint.constraint_id
        end
      end
    end
  end
end
