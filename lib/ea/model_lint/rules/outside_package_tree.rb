# frozen_string_literal: true

module Ea
  module ModelLint
    module Rules
      # Elements no package tree walk reaches: a classifier whose package
      # is not in the model, or a package whose parent is not.
      class OutsidePackageTree < Base
        RULE = "outside_package_tree"

        def findings
          stray_classifiers + stray_packages
        end

        private

        def stray_classifiers
          classifiers.filter_map do |classifier|
            next if package_by_id.key?(classifier.package_id)

            finding(RULE, "error", classifier,
                    "\"#{classifier.name}\" sits outside the package tree " \
                    "(package #{classifier.package_id.inspect})")
          end
        end

        def stray_packages
          packages.filter_map do |package|
            next if package.parent_id.nil? || package_by_id.key?(package.parent_id)

            finding(RULE, "error", package,
                    "package \"#{package.name}\" has no parent " \
                    "#{package.parent_id.inspect} in the model")
          end
        end
      end
    end
  end
end
