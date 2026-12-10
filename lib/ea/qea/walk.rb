# frozen_string_literal: true

module Ea
  module Qea
    # Shared walk layer: the ordered, adoption-filtered inventory of a
    # QEA database that the output shapers (the QEA→XMI transformer,
    # the UML factory) consume instead of each re-walking the tables.
    module Walk
      autoload :Plan, "ea/qea/walk/plan"
    end
  end
end
