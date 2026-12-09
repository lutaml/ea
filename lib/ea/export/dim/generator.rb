# frozen_string_literal: true

module Ea
  module Export
    module Dim
      # `.call(model, **opts) → String` (JSON) for the `ea export dim`
      # command — the Export command's callable contract.
      class Generator
        def self.call(model, **_opts)
          new(model).call
        end

        attr_reader :model

        def initialize(model)
          @model = model
        end

        def call
          Exporter.new(model).export_json + "\n"
        end
      end
    end
  end
end
