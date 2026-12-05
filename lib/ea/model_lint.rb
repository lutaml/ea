# frozen_string_literal: true

require "lutaml/model"

module Ea
  # Model lint over the canonical Ea::Model::Document: the questions a
  # content owner asks of a project file or an export before trusting it.
  module ModelLint
    autoload :Finding, "ea/model_lint/finding"
    autoload :Report, "ea/model_lint/report"
    autoload :Engine, "ea/model_lint/engine"
    autoload :TextReporter, "ea/model_lint/text_reporter"
    autoload :Rules, "ea/model_lint/rules"
  end
end
