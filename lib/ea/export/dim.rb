# frozen_string_literal: true

module Ea
  module Export
    # Diagram Interchange Model (DIM 0.1) export — the graph document
    # the Etassia engine lays out and draws.
    module Dim
      autoload :Exporter, "ea/export/dim/exporter"
      autoload :Generator, "ea/export/dim/generator"
    end
  end
end
