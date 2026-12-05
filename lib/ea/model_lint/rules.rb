# frozen_string_literal: true

module Ea
  module ModelLint
    # The rules a model is asked about. Each takes the canonical
    # document and answers with findings; a rule never edits the model.
    module Rules
      autoload :DuplicateNames, "ea/model_lint/rules/duplicate_names"
      autoload :AmbiguousNames, "ea/model_lint/rules/ambiguous_names"
      autoload :SharedAttributePositions,
               "ea/model_lint/rules/shared_attribute_positions"
      autoload :OutsidePackageTree, "ea/model_lint/rules/outside_package_tree"
      autoload :MissingConnectorEnds,
               "ea/model_lint/rules/missing_connector_ends"

      # Shared reads over the document: a rule subclasses this and
      # implements #findings.
      class Base
        # @param document [Ea::Model::Document]
        def initialize(document)
          @document = document
        end

        private

        def classifiers
          @classifiers ||= @document.classifiers
        end

        def packages
          @packages ||= @document.packages
        end

        def package_by_id
          @package_by_id ||= packages.to_h { |package| [package.id, package] }
        end

        # The package path a classifier sits in.
        def package_path(classifier)
          @document.package_paths[classifier.package_id] ||
            classifier.package_name
        end

        def finding(rule, severity, element, message, package: nil)
          Finding.new(
            rule: rule, severity: severity,
            element_id: element&.id, element_name: element&.name,
            package: package, message: message
          )
        end
      end
    end
  end
end
