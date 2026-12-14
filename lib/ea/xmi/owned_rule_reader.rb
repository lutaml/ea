# frozen_string_literal: true

require "leptris"

module Ea
  module Xmi
    # Reads a classifier's own OCL invariants out of the export's text.
    #
    # EA writes an invariant as an `<ownedRule>` child of the constrained
    # `<packagedElement>`: the rule's `name` is the invariant's label and
    # its `<specification>` element carries the OCL body. The xmi gem does
    # not model `ownedRule`, so the text is streamed once — as
    # Sources::Xmi::ConstraintBuilder does for the extension's element
    # constraints — and the rules are grouped by the element that owns them.
    #
    # A package repeats every invariant of its classifiers as its own
    # unnamed `<ownedRule>`, with the label prefixed to the body
    # (`lengthOfList : inv: ...`). Those copies describe the classifiers
    # and would render each invariant twice, so a package's rules are not
    # read: an invariant is reported once, by the classifier it constrains,
    # with the label and the body as separate fields.
    class OwnedRuleReader
      # One classifier-owned invariant: `name` is its label, `body` its OCL.
      Rule = Struct.new(:name, :body, keyword_init: true)

      OWNER_ELEMENT = "packagedElement"
      RULE_ELEMENT = "ownedRule"
      BODY_ELEMENT = "specification"
      PACKAGE_TYPE = "uml:Package"

      # @param xml_text [String] an export's XML text, UTF-8 encoded
      def initialize(xml_text)
        @xml_text = xml_text
      end

      # @param xml_text [String] an export's XML text, UTF-8 encoded
      # @return [Hash{String => Array<Rule>}] each classifier's invariants
      #   keyed by the classifier's xmi id, in document order
      def self.read(xml_text)
        new(xml_text).grouped_by_owner
      end

      # @return [Hash{String => Array<Rule>}]
      def grouped_by_owner
        @owners = []
        @rules = Hash.new { |hash, key| hash[key] = [] }
        @rule = nil
        Leptris::XML::Pull.parse(@xml_text).each { |event| visit(event) }
        @rules
      end

      private

      def visit(event)
        case event.type
        when :start_element
          enter(event)
        when :end_element
          leave(event.name)
        end
      end

      def enter(event)
        case event.name
        when OWNER_ELEMENT
          @owners.push(event.attrs)
        when RULE_ELEMENT
          @rule = Rule.new(name: unescape(event.attrs&.fetch("name", nil)))
        when BODY_ELEMENT
          @rule.body = unescape(event.attrs&.fetch("body", nil)) if @rule
        end
      end

      def leave(name)
        case name
        when OWNER_ELEMENT
          @owners.pop
        when RULE_ELEMENT
          return unless @rule && classifier_owned?

          @rules[@owners.last&.fetch("xmi:id", nil)] << @rule
          @rule = nil
        end
      end

      # A package's own rules are its repetition of its classifiers' ones.
      def classifier_owned?
        @owners.last&.fetch("xmi:type", nil) != PACKAGE_TYPE
      end

      # EA entity-escapes the model's own text inside the attribute, so the
      # rule's `-&gt;` is the OCL `->` it stands for.
      def unescape(text)
        CGI.unescapeHTML(text.to_s)
      end
    end
  end
end
