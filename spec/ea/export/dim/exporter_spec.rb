# frozen_string_literal: true

require "spec_helper"
require "ea/cli"
require "json"
require "tmpdir"

RSpec.describe Ea::Export::Dim do
  # A hand-built model with every formation element the exporter
  # handles: a stereotyped class with properties and operations, an
  # enumeration, a generalization, a realization, an association with
  # role names and raw multiplicities, and a primitive-typed property
  # whose edge target must not become a node.
  let(:document) do
    doc = Ea::Model::Document.new
    doc.packages << Ea::Model::Package.new(id: "pkg-1", name: "Model Root")
    doc.classifiers << Ea::Model::Klass.new(
      id: "cls-ice", name: "IceLead", stereotype_refs: ["Entity"],
      visibility: "public",
      properties: [
        Ea::Model::Property.new(id: "prop-1", name: "width", visibility: "public",
                                type_name: "Real", is_derived: true,
                                multiplicity_raw: "1..*"),
        Ea::Model::Property.new(id: "prop-2", name: "kind", visibility: "private",
                                type_ref: "enum-kind")
      ],
      operations: [
        Ea::Model::Operation.new(id: "op-1", name: "melt", visibility: "public",
                                 return_type_name: "Water",
                                 parameters: [Ea::Model::Parameter.new(name: "heat",
                                                                       type_name: "Real")]),
        Ea::Model::Operation.new(id: "op-2", name: "drift", visibility: "public",
                                 is_abstract: true)
      ]
    )
    doc.classifiers << Ea::Model::Enumeration.new(
      id: "enum-kind", name: "IceKind", stereotype_refs: [],
      properties: [], operations: []
    )
    doc.classifiers << Ea::Model::Klass.new(
      id: "cls-water", name: "Water", stereotype_refs: [],
      properties: [], operations: []
    )
    doc.relationships << Ea::Model::Generalization.new(
      id: "gen-1", specific_id: "cls-ice", general_id: "cls-water"
    )
    doc.relationships << Ea::Model::Realization.new(
      id: "real-1", realizing_id: "cls-water", contract_id: "cls-ice"
    )
    doc.relationships << Ea::Model::Association.new(
      id: "assoc-1", source_id: "cls-ice", target_id: "cls-water",
      source_role_name: "leads", target_role_name: "medium",
      source_multiplicity_raw: "0..*", target_multiplicity_raw: "1"
    )
    doc.relationships << Ea::Model::Dependency.new(id: "dep-1")
    doc
  end

  describe Ea::Export::Dim::Exporter do
    subject(:exported) { described_class.new(document).export }

    it "uses the uml-class notation and DIM 0.1" do
      expect(exported["dim"]).to eq("0.1")
      expect(exported["notation"]).to eq("uml-class")
    end

    it "names the graph after the root package" do
      expect(exported.dig("graph", "id")).to eq("model-Model Root")
    end

    it "creates one node per class-like classifier" do
      ids = exported.dig("graph", "children").map { |node| node["id"] }

      expect(ids).to contain_exactly("classifier-cls-ice", "classifier-enum-kind",
                                     "classifier-cls-water")
    end

    it "renders properties and operations as member blocks" do
      ice = exported.dig("graph", "children").find { |n| n["id"] == "classifier-cls-ice" }
      texts = ice["content"].map { |entry| entry["text"] }

      expect(texts).to include("+/width: Real [1..*]")
      expect(texts).to include("-kind: IceKind")
      expect(texts).to include("+melt(heat: Real): Water")
      expect(texts).to include("+drift() {abstract}")
    end

    it "renders stereotypes as stereotype blocks" do
      ice = exported.dig("graph", "children").find { |n| n["id"] == "classifier-cls-ice" }
      stereotypes = ice["content"].select { |entry| entry["role"] == "stereotype" }

      expect(stereotypes.map { |entry| entry["text"] }).to eq(["<< Entity >>"])
    end

    it "sizes nodes from their content" do
      ice = exported.dig("graph", "children").find { |n| n["id"] == "classifier-cls-ice" }
      kind = exported.dig("graph", "children").find { |n| n["id"] == "classifier-enum-kind" }

      expect(ice["height"]).to eq(24 + (22 * ice["content"].length))
      expect(kind["height"]).to eq(24 + (22 * kind["content"].length))
    end

    it "emits generalization, realization and association edges" do
      styles = exported.dig("graph", "edges").map { |edge| edge["style"] }

      expect(styles).to contain_exactly("generalization", "generalization",
                                        "association")
    end

    it "carries the association end texts as edge labels" do
      assoc = exported.dig("graph", "edges")
                      .find { |edge| edge["id"] == "association-assoc-1" }

      expect(assoc["labels"]).to eq(["leads [0..*]", "medium [1]"])
    end

    it "never draws a dependency edge" do
      ids = exported.dig("graph", "edges").map { |edge| edge["id"] }

      expect(ids).not_to include(a_string_including("dep-1"))
    end

    it "emits JSON that parses back to the same document" do
      parsed = JSON.parse(Ea::Export::Dim::Generator.call(document))

      expect(parsed).to eq(exported)
    end
  end

  describe "the export command" do
    it "exports a model XMI as DIM through the CLI" do
      xmi_path = fixtures_path("address_overlap_30d62231.xmi")
      output_path = File.join(Dir.mktmpdir, "out.dim.json")

      capture_stdout do
        Ea::Cli::Command::Export.new(
          sub: "dim", file: xmi_path, output: output_path
        ).call
      end
      parsed = JSON.parse(File.read(output_path))

      expect(parsed["notation"]).to eq("uml-class")
      expect(parsed.dig("graph", "children")).not_to be_empty
    ensure
      FileUtils.rm_rf(File.dirname(output_path))
    end
  end
end
