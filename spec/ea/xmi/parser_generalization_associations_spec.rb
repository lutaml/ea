# frozen_string_literal: true

require "spec_helper"
require "lutaml/uml"
require "ea/xmi"

# A generalization is a classifier's own relationship to its superclass:
# the data-dictionary templates read it off `klass.associations` with
# `where: "member_end_type", "inheritance"` and link `member_end` through
# `member_end_xmi_id`. EA records it twice in the export — as the UML
# `<generalization general="...">` child and as a `<Generalization>` entry
# in the extension's `<links>` block — and lists the same link on both the
# subclass and the superclass element.
RSpec.describe Ea::Xmi::Parser do
  let(:fixture) { fixtures_path("class_generalization_link.xmi") }

  def classes_in(document)
    document.packages.flat_map { |p| p.classes.to_a }
  end

  def klass_named(document, name)
    classes_in(document).find { |k| k.name == name }
  end

  it "lists a subclass's generalization as an inheritance association" do
    sub = klass_named(described_class.parse(fixture), "Sub")
    inheritance = sub.associations.select { |a| a.member_end_type == "inheritance" }

    expect(inheritance.size).to eq(1)
    expect(inheritance.first.member_end).to eq("Super")
    expect(inheritance.first.member_end_xmi_id).to eq("EAID_SUPER")
  end

  it "keeps the inheritance row free of association-end detail" do
    sub = klass_named(described_class.parse(fixture), "Sub")
    inheritance = sub.associations.find { |a| a.member_end_type == "inheritance" }

    expect(inheritance.member_end_attribute_name).to be_nil
    expect(inheritance.member_end_cardinality).to be_nil
  end

  it "emits only the outgoing generalization, so a superclass lists none" do
    document = described_class.parse(fixture)

    expect(klass_named(document, "Super").associations).to be_empty
  end

  it "walks a chain of generalizations one superclass per class" do
    document = described_class.parse(fixture)
    sub_sub = klass_named(document, "SubSub")
    inheritance = sub_sub.associations.select { |a| a.member_end_type == "inheritance" }

    expect(inheritance.map(&:member_end)).to eq(["Sub"])
  end

  # The published dictionary lists a data type's superclass as "None" and
  # reads a data type's parent through its `generalization` instead.
  it "leaves a data type's parent off its association rows" do
    document = described_class.parse(fixture)
    typed = document.packages.flat_map { |p| p.data_types.to_a }
                       .find { |dt| dt.name == "Typed" }

    expect(typed.associations).to be_empty
    expect(typed.generalization.general.name).to eq("Super")
  end

  it "presents the inheritance row to a template through the drops" do
    drop = described_class.serialize_to_liquid(fixture)
    sub = drop.packages.first.classes.find { |k| k.name == "Sub" }
    inheritance = sub.associations.select { |a| a.member_end_type == "inheritance" }

    expect(inheritance.map(&:member_end)).to eq(["Super"])
    expect(inheritance.map(&:member_end_xmi_id)).to eq(["EAID_SUPER"])
  end
end
