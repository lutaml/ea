# frozen_string_literal: true

require "lutaml/model"

module Ea
  module Qea
    module Models
      class BaseModel < Lutaml::Model::Serializable
        def self.primary_key_column
          raise NotImplementedError,
                "#{self} must implement .primary_key_column"
        end

        def self.table_name
          raise NotImplementedError,
                "#{self} must implement .table_name"
        end

        def primary_key
          public_send(self.class.primary_key_column)
        end

        # Stable sort key used by transformers that need to emit children in
        # EA's tree-position order. Subclasses with a different field name
        # (e.g., `pos` on t_attribute rows) override this.
        # @return [Integer]
        def sort_position
          0
        end

        # Map of EA database column names to Ruby attribute names.
        # Subclasses override this for non-trivial mappings.
        # @return [Hash<String, Symbol>]
        def self.column_map
          {}
        end

        # Create instance from database row hash.
        # Uses column_map for explicit mappings, falls back to lowercase.
        # Hydrates through lutaml-model's fast bulk constructor
        # (compiled per-attribute writers, no generic initialize walk);
        # row columns without a declared attribute — schema drift
        # between EA versions — are dropped, as the constructor path
        # implicitly did (instantiate itself raises on unknown keys).
        # @param row [Hash] database row with string keys
        # @return [BaseModel, nil] new instance or nil
        def self.from_db_row(row)
          return nil if row.nil?

          mapping = column_map
          known = db_attribute_names
          attrs = {}
          row.each do |key, value|
            name = mapping.key?(key) ? mapping[key] : key.to_s.downcase.to_sym
            attrs[name] = value if known.key?(name)
          end

          instantiate(attrs)
        end

        # Declared attribute names keyed for O(1) membership checks
        # during row hydration.
        # @return [Hash{Symbol => Object}] the model's attributes
        def self.db_attribute_names
          @db_attribute_names ||= attributes
        end
      end
    end
  end
end
