# frozen_string_literal: true

module Ea
  module Model
    # A Property is a typed slot on a Classifier (attribute or
    # navigable association end). References its type by id when
    # possible (model-internal), falling back to `type_name` for
    # primitives or external types.
    class Property < Base
      attribute :owner_id, :string              # classifier that owns it
      attribute :type_ref, :string              # id of Classifier (nil if external)
      attribute :type_name, :string             # name shown when type is external/primitive
      attribute :qualified_name, :string
      attribute :multiplicity_lower, :integer
      attribute :multiplicity_upper, :integer
      # Verbatim stored bound text (e.g. EA's literal "n") when the
      # column value is non-numeric; rendered as-is by the SVG line
      # builder while computed-unbounded uppers render as "*".
      attribute :multiplicity_upper_raw, :string   # -1 means "many"
      attribute :multiplicity_lower_raw, :string   # literal text bounds ("size")
      # Verbatim stored cardinality text (e.g. "*", "1..1", "n") for
      # association ends; EA renders connector-end multiplicities
      # exactly as stored rather than from parsed bounds.
      attribute :multiplicity_raw, :string
      attribute :default_value, :string
      attribute :is_derived, :boolean, default: false
      attribute :is_readonly, :boolean, default: false
      attribute :is_ordered, :boolean, default: false
      attribute :is_unique, :boolean, default: true
      attribute :aggregation, :string, default: -> { "none" } # none|shared|composite
      attribute :association_id, :string # non-nil when this property is a navigable end of an Association
      attribute :visibility, :string # public|protected|private|package
      attribute :position, :integer # EA's tree position (t_attribute.Pos); nil = unpositioned
      attribute :stereotype_refs, :string, collection: true, initialize_empty: true
      attribute :tagged_values, TaggedValue, collection: true, initialize_empty: true
      attribute :annotations, Annotation, collection: true, initialize_empty: true

      json do
        map "id", to: :id
        map "name", to: :name
        map "ownerId", to: :owner_id
        map "typeRef", to: :type_ref
        map "typeName", to: :type_name
        map "qualifiedName", to: :qualified_name
        map "multiplicityLower", to: :multiplicity_lower
        map "multiplicityUpperRaw", to: :multiplicity_upper_raw
        map "multiplicityRaw", to: :multiplicity_raw
        map "multiplicityUpper", to: :multiplicity_upper
        map "defaultValue", to: :default_value
        map "isDerived", to: :is_derived, render_default: true
        map "isReadonly", to: :is_readonly, render_default: true
        map "isOrdered", to: :is_ordered, render_default: true
        map "isUnique", to: :is_unique, render_default: true
        map "aggregation", to: :aggregation, render_default: true
        map "associationId", to: :association_id
        map "visibility", to: :visibility
        map "position", to: :position
        map "stereotypeRefs", to: :stereotype_refs, render_empty: true
        map "taggedValues", to: :tagged_values, render_empty: true
        map "annotations", to: :annotations, render_empty: true
      end
    end
  end
end
