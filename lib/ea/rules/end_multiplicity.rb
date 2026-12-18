# frozen_string_literal: true

module Ea
  module Rules
    # The bounds of an association end, from the free text EA writes its
    # multiplicity as: a range (`0..1`, `1..*`), or a single bound that is
    # the upper one with one as its lower — `1` is exactly one, never the
    # optional `0..1` a defaulted lower bound would make it, and `*` is
    # unbounded, 0..* in UML. An end EA leaves bare carries no bounds.
    #
    # The same text reaches the two routes through different fields — the
    # `multiplicity` attribute of an export's `<source>`/`<target>`
    # element, and t_connector's SourceCard / DestCard — so both read it
    # here, and a role's bounds do not depend on which route read the
    # model.
    module EndMultiplicity
      module_function

      # @param text [String, nil] the end's multiplicity text
      # @return [Hash{Symbol=>String, nil}] { min:, max: }; both nil for a
      #   bare end
      def bounds(text)
        multiplicity = text.to_s.strip
        return { min: nil, max: nil } if multiplicity.empty?

        bounds = multiplicity.split("..")
        min, max = if bounds.one?
                     [bounds.first == "*" ? "0" : "1", bounds.first]
                   else
                     bounds
                   end
        { min: min, max: max }
      end
    end
  end
end
