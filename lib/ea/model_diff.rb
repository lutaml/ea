# frozen_string_literal: true

require "lutaml/model"

module Ea
  # Element-level diff between two models of the same EA project (a
  # project file and its export, or two revisions), joined on EA's
  # element ids.
  module ModelDiff
    autoload :Change, "ea/model_diff/change"
    autoload :Report, "ea/model_diff/report"
    autoload :Comparator, "ea/model_diff/comparator"
    autoload :TextReporter, "ea/model_diff/text_reporter"
  end
end
