# frozen_string_literal: true

module Ea
  module Qea
    module Factory
      class StereotypeLoader
        def initialize(database)
          @database = database
        end

        def load_from_xref(ea_guid)
          return nil if ea_guid.nil?
          return nil unless @database.xrefs

          xref = find_stereotype_xref(ea_guid)
          return nil unless xref

          extract_stereotype_name(xref.description)
        end

        # A package's applied stereotype. EA records it on the
        # `Stereotypes` xref of the package's ea_guid — the record its
        # export writes the stereotype from — and on the Stereotype column
        # of the t_object row that mirrors the package, t_package itself
        # having no such column. The xref is read first.
        #
        # @param ea_package [Models::EaPackage] EA package
        # @return [String, nil] the applied stereotype's name
        def load_for_package(ea_package)
          return nil if ea_package.nil? || ea_package.ea_guid.nil?

          load_from_xref(ea_package.ea_guid) || stored_stereotype(ea_package.ea_guid)
        end

        private

        def find_stereotype_xref(ea_guid)
          @database.xrefs_for_client(ea_guid).find do |x|
            x.name == "Stereotypes" && x.type == "element property"
          end
        end

        def extract_stereotype_name(description)
          Ea::XrefFormat.stereotype_name(description)
        end

        # The Stereotype column of the element row carrying the guid.
        def stored_stereotype(ea_guid)
          stereotype = @database.find_object_by_guid(ea_guid)&.stereotype
          stereotype unless stereotype.nil? || stereotype.empty?
        end
      end
    end
  end
end
