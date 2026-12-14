# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      # Transforms EA packages to UML packages
      class PackageTransformer < BaseTransformer
        # Transform EA package to UML package
        # @param ea_package [EaPackage] EA package model
        # @return [Lutaml::Uml::Package] UML package
        def transform(ea_package)
          return nil if ea_package.nil?

          Lutaml::Uml::Package.new.tap do |pkg|
            # Map basic properties
            pkg.name = ea_package.name
            pkg.xmi_id = normalize_guid_to_xmi_format(ea_package.ea_guid,
                                                      "EAPK")

            # Map definition/notes
            pkg.definition = ea_package.notes unless
              ea_package.notes.nil? || ea_package.notes.empty?

            # Load and transform tagged values
            pkg.tagged_values = load_tagged_values(ea_package.ea_guid)

            # Load the package's applied stereotype
            stereotype = load_stereotype(ea_package)
            pkg.stereotype = [stereotype] if stereotype

            # NOTE: Child packages and contents will be loaded separately
            # to avoid circular dependencies and allow lazy loading
            # Don't initialize collections - they have default values
          end
        end

        # Transform and build complete package hierarchy
        # @param ea_package [EaPackage] Root EA package
        # @param include_children [Boolean] Whether to recursively load children
        # @return [Lutaml::Uml::Package] Complete UML package with hierarchy
        def transform_with_hierarchy(ea_package, include_children: true)
          pkg = transform(ea_package)
          return pkg unless include_children

          # Load child packages
          child_packages = plan.subpackages(ea_package)
          pkg.packages = child_packages.map do |child_pkg|
            transform_with_hierarchy(child_pkg, include_children: true)
          end

          # Load package contents (classes, diagrams, etc.)
          load_package_contents(pkg, ea_package)

          pkg
        end

        private

        # The shared walk decisions (Ea::Qea::Walk::Plan). Stateless per
        # database, so the transformer owns its own instance.
        def plan
          @plan ||= Ea::Qea::Walk::Plan.new(database)
        end

        # Load package contents (objects and diagrams)
        # @param pkg [Lutaml::Uml::Package] UML package to populate
        # @param ea_package [EaPackage] EA package the contents belong to
        def load_package_contents(pkg, ea_package)
          return if ea_package.package_id.nil?

          # Load objects (classes, etc.) in this package
          load_package_objects(pkg, ea_package)

          # Load diagrams in this package
          load_package_diagrams(pkg, ea_package.package_id)
        end

        # Maps transformer type keys to UML Package collection methods
        COLLECTION_FOR_TYPE = {
          class: :classes,
          enumeration: :enums,
          data_type: :data_types,
          instance: :instances
        }.freeze

        # Load objects for a package
        #
        # The inventory comes from the shared walk (Ea::Qea::Walk::Plan),
        # so the package contents follow EA's project-tree order. The
        # walk's adopted children stay in the flat inventory here: this
        # document model has no nesting of its own, and dropping them
        # would silently lose elements the UML document used to carry.
        #
        # @param pkg [Lutaml::Uml::Package] UML package
        # @param ea_package [EaPackage] EA package the objects belong to
        def load_package_objects(pkg, ea_package)
          plan.inventory_in(ea_package).each do |ea_obj|
            type_key = ea_obj.transformer_type
            next unless type_key && COLLECTION_FOR_TYPE.key?(type_key)

            transformer_class = TransformerRegistry.transformer_for(type_key)
            next unless transformer_class

            uml_element = transformer_class.new(database).transform(ea_obj)
            next unless uml_element

            collection = COLLECTION_FOR_TYPE[type_key]
            pkg.public_send(collection) << uml_element
          end
        end

        # Load diagrams for a package
        # @param pkg [Lutaml::Uml::Package] UML package
        # @param package_id [Integer] Package ID
        def load_package_diagrams(pkg, package_id)
          diagram_transformer = DiagramTransformer.new(database)

          ea_diagrams = database.diagrams_in_package(package_id)
          pkg.diagrams = diagram_transformer.transform_collection(ea_diagrams)
        end

        # Load the package's applied stereotype — from its `Stereotypes`
        # xref, else the Stereotype column of its t_object row
        # @param ea_package [EaPackage] EA package
        # @return [String, nil] Stereotype value (as string to match XMI format)
        def load_stereotype(ea_package)
          return nil if ea_package.nil?

          StereotypeLoader.new(database).load_for_package(ea_package)
        end

        # Check if an object appears on any diagram
        # @param object_id [Integer] Object ID
        # @return [Boolean] True if object appears on a diagram
        def appears_on_diagram?(object_id)
          return false if object_id.nil?
          return false unless database.diagram_objects

          # Check if object appears in any diagram's objects
          database.diagram_objects.any? do |dobj|
            dobj.ea_object_id == object_id
          end
        end
      end
    end
  end
end
