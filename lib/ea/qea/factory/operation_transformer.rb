# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      # Transforms EA operations to UML operations
      class OperationTransformer < BaseTransformer
        # Transform EA operation to UML operation
        # @param ea_operation [EaOperation] EA operation model
        # @return [Lutaml::Uml::Operation] UML operation
        def transform(ea_operation)
          return nil if ea_operation.nil?

          fields = {
            name: ea_operation.name,
            return_type: ea_operation.type,
            visibility: map_visibility(ea_operation.scope),
            xmi_id: ea_operation.ea_guid,
            # Parameter type string built from the operation parameters
            parameter_type: build_parameter_type(ea_operation)
          }
          unless ea_operation.notes.nil? || ea_operation.notes.empty?
            fields[:definition] =
              normalize_note(ea_operation.notes)
          end
          fields[:stereotype] = [ea_operation.stereotype] if ea_operation.stereotype && !ea_operation.stereotype.empty?

          Lutaml::Uml::Operation.instantiate(fields)
        end

        private

        # Build parameter type string from operation parameters
        # @param ea_operation [EaOperation] EA operation
        # @return [String, nil] Parameter type string
        def build_parameter_type(ea_operation)
          # Load parameters for this operation
          params = load_parameters(ea_operation.operationid)
          return nil if params.empty?

          # Filter out return parameters and build parameter string
          input_params = params.reject(&:return?)
          return nil if input_params.empty?

          input_params.map do |param|
            type_str = param.type || "void"
            "#{param.name}: #{type_str}"
          end.join(", ")
        end

        # Load parameters for an operation
        # @param operation_id [Integer] Operation ID
        # @return [Array<EaOperationParam>] Operation parameters
        def load_parameters(operation_id)
          return [] if operation_id.nil?

          database.operation_params_for(operation_id)
                  .sort_by { |p| p.pos || 0 }
        end
      end
    end
  end
end
