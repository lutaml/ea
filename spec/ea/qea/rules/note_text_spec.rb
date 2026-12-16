# frozen_string_literal: true

require "spec_helper"

# EA's note editor is HTML-aware, so a QEA stores a note's text
# HTML-escaped: an attribute note reads `&lt;&lt;ref&gt;&gt;`. An XMI
# export XML-encodes the same string one more layer and the XML parser
# decodes it back to this encoded text, so normal notes keep their
# entities; constraint text is unescaped as OwnedRuleReader unescapes
# owned rules on the XMI route.
RSpec.describe Ea::Qea::Rules::NoteText do
  it "keeps entities as the XMI documentation value does" do
    expect(described_class.normalize("with stereotype &lt;&lt;refine&gt;&gt;"))
      .to eq("with stereotype &lt;&lt;refine&gt;&gt;")
  end

  it "keeps a plain ampersand entity" do
    expect(described_class.normalize("Observations &amp; Measurements"))
      .to eq("Observations &amp; Measurements")
  end

  it "decodes entities when asked, as owned rules do" do
    expect(described_class.normalize("inv: list-&gt;size() = 16 and p &lt;= 1",
                                     decode_entities: true))
      .to eq("inv: list->size() = 16 and p <= 1")
  end

  it "leaves text without entities as it is" do
    expect(described_class.normalize("Relates an OASIS address object to the Address."))
      .to eq("Relates an OASIS address object to the Address.")
  end

  it "converts a styled note and preserves its entity" do
    rtf = "{\\rtf1\\ansi a &gt; b\\par}"

    expect(described_class.normalize(rtf)).to eq("a &gt; b")
  end

  it "strips the note and gives it Unix line endings" do
    expect(described_class.normalize("  First.\r\nSecond.&gt;\r\n")).to eq("First.\nSecond.&gt;")
  end

  it "answers nil for no note" do
    expect(described_class.normalize(nil)).to be_nil
  end
end
