# frozen_string_literal: true

require "spec_helper"

# EA's note editor is HTML-aware, so a QEA stores a note's text
# HTML-escaped: an OCL body reads `inv: list-&gt;size() = 16`, an
# ampersand `&amp;`. An export hands the same note to the XMI route
# already decoded by the XML parser; a row read straight from the
# database is not. The QEA note rule decodes it, so a definition reaches
# a table as the text its author wrote whichever route read the model.
RSpec.describe Ea::Qea::Rules::NoteText do
  it "decodes the entities of an OCL body" do
    expect(described_class.normalize("inv: list-&gt;size() = 16 and p &lt;= 1"))
      .to eq("inv: list->size() = 16 and p <= 1")
  end

  it "decodes an ampersand" do
    expect(described_class.normalize("Observations &amp; Measurements"))
      .to eq("Observations & Measurements")
  end

  it "decodes every escape of a stereotype-like note" do
    expect(described_class.normalize("with stereotype &lt;&lt;refine&gt;&gt;"))
      .to eq("with stereotype <<refine>>")
  end

  it "leaves text without entities as it is" do
    expect(described_class.normalize("Relates an OASIS address object to the Address."))
      .to eq("Relates an OASIS address object to the Address.")
  end

  it "converts a styled note and decodes it" do
    rtf = "{\\rtf1\\ansi a &gt; b\\par}"

    expect(described_class.normalize(rtf)).to eq("a > b")
  end

  it "strips the note and gives it Unix line endings" do
    expect(described_class.normalize("  First.\r\nSecond.&gt;\r\n")).to eq("First.\nSecond.>")
  end

  it "answers nil for no note" do
    expect(described_class.normalize(nil)).to be_nil
  end
end
