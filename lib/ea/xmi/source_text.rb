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
      # The XML declaration opens the export and ends at its first `?>`;
      # only its leading bytes are inspected — the encoding sniff never
      # scans document content.
      DECLARATION_LIMIT = 1024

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
        name = declared_encoding_name(bytes)
        return nil unless name

        Encoding.find(name)
      rescue ArgumentError
        nil
      end

      # The value of the declaration's `encoding` pseudo-attribute, read
      # off the declaration alone (no pattern over the document content).
      #
      # @param bytes [String] the export's raw bytes
      # @return [String, nil] the encoding name as written
      def declared_encoding_name(bytes)
        head = bytes.byteslice(0, DECLARATION_LIMIT) || bytes
        return nil unless head.start_with?("<?xml")

        declaration_end = head.index("?>")
        return nil unless declaration_end

        declaration = head[0, declaration_end]
        index = declaration.index("encoding")
        return nil unless index

        rest = declaration[(index + "encoding".size)..]
        equals = rest.index("=")
        return nil unless equals

        quoted = rest[(equals + 1)..].lstrip
        quote = quoted[0]
        return nil unless quote == '"' || quote == "'"

        closing = quoted.index(quote, 1)
        closing && closing > 1 ? quoted[1...closing] : nil
      end
    end
  end
end
