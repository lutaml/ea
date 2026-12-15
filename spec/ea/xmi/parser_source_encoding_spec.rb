# frozen_string_literal: true

require "spec_helper"
require "lutaml/uml"
require "ea/xmi"

# An XMI export declares its own encoding, and Sparx writes windows-1252:
# the typographic characters in CityGML's model text (®, ’, “ ”, ä, ü) are
# single bytes there. Read as UTF-8 they are not characters at all and the
# parser replaces each with "?"; the declared encoding is honoured instead
# and the text arrives as UTF-8.
RSpec.describe Ea::Xmi::Parser do
  let(:fixture) { fixtures_path("windows_1252_encoding.xmi") }

  def klass_in(document)
    document.packages.flat_map { |p| p.classes.to_a }.find { |k| k.name.start_with?("MasterMap") }
  end

  it "reads a windows-1252 name as its own characters" do
    name = klass_in(described_class.parse(fixture)).name

    expect(name).to eq("MasterMap®")
    expect(name.encoding).to eq(Encoding::UTF_8)
    expect(name.valid_encoding?).to be(true)
  end

  it "reads windows-1252 documentation as its own characters" do
    definition = klass_in(described_class.parse(fixture)).definition

    expect(definition)
      .to eq("MasterMap® is the OS UK master map of the earth’s surface, " \
             "a “proprietory” dataset.")
    expect(definition.valid_encoding?).to be(true)
  end

  it "reads a UTF-8 export unchanged" do
    document = described_class.parse(fixtures_path("associationclass.xmi"))
    names = document.packages.flat_map { |p| p.classes.to_a }.map(&:name)

    expect(names).to contain_exactly("ClassA", "ClassB")
    expect(names).to all(have_attributes(encoding: Encoding::UTF_8))
  end

  it "reads the same characters from a UTF-8 export" do
    utf8 = klass_in(described_class.parse(fixtures_path("utf8_encoding.xmi")))
    windows = klass_in(described_class.parse(fixture))

    expect(utf8.name).to eq(windows.name)
    expect(utf8.definition).to eq(windows.definition)
    expect(utf8.definition).to include("“proprietory”")
  end
end

RSpec.describe Ea::Xmi::SourceText do
  it "reads the declared encoding off the XML declaration alone" do
    bytes = '<?xml version="1.0" encoding="windows-1252"?><x/>'.b

    expect(described_class.declared_encoding_name(bytes)).to eq("windows-1252")
  end

  it "ignores an encoding mention past the declaration" do
    bytes = '<?xml version="1.0"?><x><?xml encoding="windows-1252"?></x>'.b

    expect(described_class.declared_encoding_name(bytes)).to be_nil
  end
end
