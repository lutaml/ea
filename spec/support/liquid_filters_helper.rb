# frozen_string_literal: true

# The plugin's templates pass definition cells through its own
# `html2adoc` filter. Rendering those snippets in the ea gem's specs
# needs the filter to exist; as a pass-through it leaves the drop's
# text exactly as the drop produced it, which is what these specs
# assert on.
require "ea/xmi"

module LiquidHtml2AdocPassThrough
  def html2adoc(input)
    input
  end
end

Liquid::Template.register_filter(LiquidHtml2AdocPassThrough)
