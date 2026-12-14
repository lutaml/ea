# frozen_string_literal: true

require "spec_helper"
require "lutaml/uml"
require "ea/xmi"

# A classifier's OCL invariants are `<ownedRule>` children of its
# `<packagedElement>`: the rule's `name` is the invariant's label and its
# `<specification>` carries the OCL body. EA repeats each invariant once
# more at the owning package's level, unnamed, with the label prefixed to
# the body — that copy is the same invariant, not a second one.
#
# The data-dictionary template reads `constraint.body` as the label and
# `constraint.definition` as the OCL listing.
RSpec.describe Ea::Xmi::Parser do
  let(:fixture) { fixtures_path("class_owned_rule.xmi") }

  def klass_named(document, name)
    document.packages.flat_map { |p| p.classes.to_a }.find { |k| k.name == name }
  end

  it "reads a classifier's own rule with its label and OCL body" do
    matrix = klass_named(described_class.parse(fixture), "TransformationMatrix")

    expect(matrix.constraints.size).to eq(1)
    expect(matrix.constraints.first.body).to eq("lengthOfList")
    expect(matrix.constraints.first.definition).to eq("inv: list->size() = 16")
  end

  it "keeps the OCL body's own line breaks and entity escapes" do
    cloud = klass_named(described_class.parse(fixture), "PointCloud")

    expect(cloud.constraints.first.body).to eq("inlineOrExternalPointCloud")
    expect(cloud.constraints.first.definition)
      .to eq("inv: (points->notEmpty() and mimeType->isEmpty())\n" \
             "xor (points->isEmpty() and mimeType->notEmpty())")
  end

  it "reports an invariant once, not again from the package's copy" do
    matrix = klass_named(described_class.parse(fixture), "TransformationMatrix")

    expect(matrix.constraints.map(&:body)).to eq(["lengthOfList"])
  end

  it "leaves a classifier without invariants empty" do
    plain = klass_named(described_class.parse(fixture), "Plain")

    expect(plain.constraints).to be_empty
  end

  it "exposes the label and the OCL body through the drops" do
    drop = described_class.serialize_to_liquid(fixture)
    matrix = drop.packages.first.classes.find { |k| k.name == "TransformationMatrix" }

    expect(matrix.constraints.map(&:body)).to eq(["lengthOfList"])
    expect(matrix.constraints.map(&:definition)).to eq(["inv: list->size() = 16"])
  end
end
