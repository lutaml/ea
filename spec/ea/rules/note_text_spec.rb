# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Rules::NoteText do
  describe ".normalize" do
    it "returns nil for nil" do
      expect(described_class.normalize(nil)).to be_nil
    end

    it "drops the surrounding whitespace of plain text" do
      expect(described_class.normalize("  A note.\n\n")).to eq("A note.")
    end

    it "normalizes Windows line endings" do
      expect(described_class.normalize("Line one.\r\nLine two."))
        .to eq("Line one.\nLine two.")
    end

    it "reads RTF notes as plain text" do
      rtf = "{\\rtf1\\ansi Note {\\b bold} text\\par  second line}"

      expect(described_class.normalize(rtf)).to eq("Note bold text\n second line")
    end
  end
end
