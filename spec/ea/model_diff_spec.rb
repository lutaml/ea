# frozen_string_literal: true

require "spec_helper"
require "ea/model_diff"

RSpec.describe Ea::ModelDiff::Comparator do
  def packages
    [model_package(1, "Model", 0), model_package(2, "Alpha", 1),
     model_package(3, "Beta", 1)]
  end

  def base_members
    [model_object(13, "Base", 2), model_object(14, "Child", 2)]
  end

  let(:old_document) do
    model_document(
      packages: packages,
      objects: [
        model_object(10, "Node", 2, note: "A node.\n"),
        model_object(11, "Old", 2),
        model_object(12, "Gone", 2)
      ] + base_members,
      attributes: [
        model_attribute(40, 10, "a", 0),
        model_attribute(41, 10, "b", 1),
        model_attribute(42, 10, "c", 2, type: "Integer")
      ],
      connectors: [
        model_connector(50, "Generalization", 14, 13),
        model_connector(51, "Association", 10, 11)
      ]
    )
  end

  let(:new_document) do
    model_document(
      packages: packages,
      objects: [
        model_object(10, "Node2", 3, note: "Renamed.\n"),
        model_object(11, "Old", 2, type: "DataType"),
        model_object(15, "Fresh", 2)
      ] + base_members,
      attributes: [
        model_attribute(40, 10, "a", 2, type: "Integer"),
        model_attribute(42, 10, "c", 0, type: "Integer"),
        model_attribute(43, 10, "d", 1)
      ],
      connectors: [
        model_connector(50, "Generalization", 14, 10),
        model_connector(52, "Association", 10, 13)
      ]
    )
  end

  let(:report) do
    described_class.new(old_document, new_document)
                   .report(old_source: "old.qea", new_source: "new.xmi")
  end

  def change_for(kind, name)
    changes = report.changes_for(kind).select { |c| c.element_name == name }
    expect(changes.size).to eq(1)
    changes.first
  end

  it "sees no change between a model and itself" do
    same = described_class.new(old_document, old_document)
                          .report(old_source: "a.qea", new_source: "b.qea")

    expect(same).to be_identical
    expect(same.changes).to be_empty
  end

  it "reports an element only one side has as added or removed" do
    added = change_for("added", "Fresh")
    removed = change_for("removed", "Gone")

    expect(added.element_kind).to eq("class")
    expect(added.element_id).to eq("C0000015-0000-4000-8000-000000000000")
    expect(removed.element_kind).to eq("class")
  end

  it "reports a rename, a move and a retype as changes to the same element" do
    expect(change_for("renamed", "Node2").before).to eq("Node")
    expect(change_for("renamed", "Node2").after).to eq("Node2")
    expect(change_for("moved", "Node2")).to have_attributes(
      before: "Model::Alpha", after: "Model::Beta"
    )
    expect(change_for("retyped", "Old")).to have_attributes(
      before: "class", after: "data_type"
    )
  end

  it "reports a changed note with both texts" do
    expect(change_for("notes", "Node2")).to have_attributes(
      before: "A node.", after: "Renamed."
    )
  end

  it "names each attribute difference and a change of order" do
    detail = change_for("attributes", "Node2").detail

    expect(detail).to include("+d", "-b", "a: String 0..1 -> Integer 0..1",
                              "order: a, c -> c, a")
  end

  it "reports a changed parent by the generals' names" do
    expect(change_for("parent", "Child")).to have_attributes(
      before: "Base", after: "Node2"
    )
  end

  it "reports the connectors an element gained and lost by the other end" do
    node2 = change_for("connectors", "Node2")
    child = change_for("connectors", "Child")

    expect(node2.detail).to include("-association Old [K0000051-0000-4000-8000-000000000000]")
    expect(node2.detail).to include("+association Base [K0000052-0000-4000-8000-000000000000]")
    expect(child.detail).to include("-generalization Base [K0000050-0000-4000-8000-000000000000]")
    expect(child.detail).to include("+generalization Node2 [K0000050-0000-4000-8000-000000000000]")
    expect(change_for("connectors", "Old").detail).to include("-association Node [")
    expect(change_for("connectors", "Base").detail).to include("+association Node2")
  end

  it "reports relationships only one side has by their kind" do
    added = report.changes_for("added").find { |c| c.element_kind == "association" }
    removed = report.changes_for("removed").find { |c| c.element_kind == "association" }

    expect(added.element_id).to eq("K0000052-0000-4000-8000-000000000000")
    expect(removed.element_id).to eq("K0000051-0000-4000-8000-000000000000")
  end

  it "serializes to JSON through the model" do
    json = JSON.parse(report.to_json)

    expect(json["oldSource"]).to eq("old.qea")
    expect(json["changes"].size).to eq(report.changes.size)
    kinds = json["changes"].map { |change| change["kind"] }.uniq
    expect(kinds).to include("added", "removed", "renamed", "moved", "retyped",
                             "notes", "attributes", "parent", "connectors")
  end

  describe "Ea::ModelDiff::TextReporter" do
    it "groups the changes by kind in a fixed order and counts them" do
      text = Ea::ModelDiff::TextReporter.new(report).render

      expect(text).to start_with("old.qea -> new.xmi: ")
      positions = %w[added removed renamed moved retyped notes attributes
                     parent connectors]
                  .map { |kind| text.index(/^\s*#{kind}\s/) }
      expect(positions).to eq(positions.sort)
      expect(text).to include("added: ", "connectors: ")
    end

    it "says so when the models are identical" do
      same = Ea::ModelDiff::Report.new(old_source: "a.qea", new_source: "b.qea")

      expect(Ea::ModelDiff::TextReporter.new(same).render)
        .to eq("a.qea and b.qea are identical\n")
    end
  end
end
