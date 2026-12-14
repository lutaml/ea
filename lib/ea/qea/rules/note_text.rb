# frozen_string_literal: true

require "cgi"

module Ea
  module Qea
    module Rules
      # Plain text from a note field as a QEA stores it. EA's note editor
      # is HTML-aware, so the database carries a note's text HTML-escaped:
      # an OCL body reads `inv: list-&gt;size() = 16`, an ampersand `&amp;`.
      # An export hands the same note to the XMI route already decoded by
      # the XML parser; a row read straight from the database is not.
      #
      # Every QEA note path — a class's definition, an attribute's, a
      # role's, a constraint's OCL body, a package's description — reads
      # through here, so a definition reaches a table as its author wrote
      # it whichever route read the model.
      module NoteText
        module_function

        # @param text [String, nil] a QEA note field: RTF when styled,
        #   HTML-escaped otherwise
        # @return [String, nil] plain text with Unix line endings, or nil
        def normalize(text)
          return nil if text.nil?

          Ea::Rules::NoteText.normalize(decode(Ea::Rtf.to_text(text)))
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
