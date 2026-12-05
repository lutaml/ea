# frozen_string_literal: true

module Ea
  module Cli
    module Command
      autoload :Base, "ea/cli/command/base"
      autoload :List, "ea/cli/command/list"
      autoload :Diagrams, "ea/cli/command/diagrams"
      autoload :Validate, "ea/cli/command/validate"
      autoload :Stats, "ea/cli/command/stats"
      autoload :Parse, "ea/cli/command/parse"
      autoload :Convert, "ea/cli/command/convert"
      autoload :Spa, "ea/cli/command/spa"
      autoload :Svg, "ea/cli/command/svg"
      autoload :Render, "ea/cli/command/render"
      autoload :Export, "ea/cli/command/export"
      autoload :Mdg, "ea/cli/command/mdg"
      autoload :Diff, "ea/cli/command/diff"
      autoload :Lint, "ea/cli/command/lint"
      autoload :ModelLint, "ea/cli/command/model_lint"
      autoload :ModelDiff, "ea/cli/command/model_diff"
      autoload :Query, "ea/cli/command/query"
      autoload :Info, "ea/cli/command/info"
    end
  end
end
