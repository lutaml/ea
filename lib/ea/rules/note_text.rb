# frozen_string_literal: true

module Ea
  module Rules
    # Plain text from an EA note field (RTF when styled, plain otherwise),
    # with Unix line endings and no surrounding whitespace, which is how a
    # definition reaches a table whichever route read the model.
    module NoteText
      module_function

      # @param text [String, nil] an EA note or a documentation value
      # @return [String, nil] plain text
      def normalize(text)
        return nil if text.nil?

        Ea::Rtf.to_text(text).gsub("\r\n", "\n").strip
      end
    end
  end
end
