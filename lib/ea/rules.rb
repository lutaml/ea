# frozen_string_literal: true

module Ea
  # EA-domain semantic rules shared across input formats (QEA rows and
  # Sparx XMI). Format-specific traversal lives in Qea::Rules.
  module Rules
    autoload :AttributeOrder, "ea/rules/attribute_order"
    autoload :EndMultiplicity, "ea/rules/end_multiplicity"
    autoload :GeneralAttributeMapping, "ea/rules/general_attribute_mapping"
    autoload :Namespacing, "ea/rules/namespacing"
    autoload :NoteText, "ea/rules/note_text"
    autoload :TreeOrder, "ea/rules/tree_order"
  end
end
