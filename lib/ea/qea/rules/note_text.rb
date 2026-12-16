# frozen_string_literal: true

require "cgi"

module Ea
  module Qea
    module Rules
      # Plain text from a note field as a QEA stores it. EA's note editor
      # is HTML-aware, so the database carries a note's text HTML-escaped:
      # an OCL body reads `inv: list-&gt;size() = 16`, an ampersand `&amp;`.
      # An XMI export encodes the same text one XML layer further and the
      # XML parser decodes it back to this exact encoded text, so normal
      # notes keep their entities. Constraint text is unescaped instead,
      # as OwnedRuleReader unescapes owned-rule bodies on the XMI route.
      module NoteText
        module_function

        # @param text [String, nil] a QEA note field: RTF when styled,
        #   HTML-escaped otherwise
        # @param decode_entities [Boolean] unescape HTML entities
        # @return [String, nil] plain text with Unix line endings, or nil
        def normalize(text, decode_entities: false)
          return nil if text.nil?

          normalized = Ea::Rules::NoteText.normalize(Ea::Rtf.to_text(text))
          decode_entities ? decode(normalized) : normalized
        end

        # @param text [String, nil] a note's plain text
        # @return [String] the text with EA's HTML entities decoded
        def decode(text)
          CGI.unescapeHTML(text.to_s)
        end
      end
    end
  end
end
