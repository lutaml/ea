# frozen_string_literal: true

module Ea
  module ModelDiff
    # One difference between two models. `kind` says what changed,
    # `before` and `after` hold the two values when there are two.
    class Change < Lutaml::Model::Serializable
      KINDS = %w[added removed renamed moved retyped notes attributes
                 parent connectors].freeze

      attribute :kind, :string
      attribute :element_kind, :string
      attribute :element_id, :string
      attribute :element_name, :string
      attribute :detail, :string
      attribute :before, :string
      attribute :after, :string

      json do
        map "kind", to: :kind
        map "elementKind", to: :element_kind
        map "elementId", to: :element_id
        map "elementName", to: :element_name
        map "detail", to: :detail
        map "before", to: :before
        map "after", to: :after
      end
    end
  end
end
