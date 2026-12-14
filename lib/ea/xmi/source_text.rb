# frozen_string_literal: true

module Ea
  module Xmi
    # Reads an XMI export as UTF-8 text.
    #
    # An export declares its own encoding in the XML declaration, and Sparx
    # writes `windows-1252`: the typographic characters a model's text
    # carries (®, ’, “ ”, ä, ü) are single bytes there. Ruby's default
    # external encoding reads those bytes as UTF-8, where they are not
    # characters at all, and the XML parser replaces each with "?" before
    # anything else sees it. The declared encoding is honoured instead, and
    # the text is handed on as UTF-8 whether the file declared UTF-8 or not.
    module SourceText
      # `<?xml version='1.0' encoding='windows-1252' ?>`
      DECLARED_ENCODING = /<\?xml\s[^>]*?encoding\s*=\s*["']([^"']+)["']/

      # A byte the declared encoding does not define — the five codes
      # windows-1252 leaves unassigned, for instance — has no character to
      # become; it is replaced rather than raised on.
      UNDEFINED = :replace

      module_function

      # @param source [String, #read] a path, or an IO over the export
      # @return [String] the export's XML text, UTF-8 encoded
      def read(source)
        bytes = source.respond_to?(:read) ? source.read : File.read(source.to_s)
        decode(bytes.force_encoding(Encoding::BINARY))
      end

      # @param bytes [String] the export's raw bytes, binary encoded
      # @return [String] the same text as UTF-8
      def decode(bytes)
        encoding = declared_encoding(bytes)
        return bytes.force_encoding(Encoding::UTF_8) unless encoding

        bytes.force_encoding(encoding)
               .encode(Encoding::UTF_8, invalid: UNDEFINED, undef: UNDEFINED)
      end

      # @param bytes [String] the export's raw bytes
      # @return [Encoding, nil] the declared encoding, nil when the
      #   declaration names none this Ruby knows
      def declared_encoding(bytes)
        name = DECLARED_ENCODING.match(bytes)&.captures&.first
        return nil unless name

        Encoding.find(name)
      rescue ArgumentError
        nil
      end
    end
  end
end
