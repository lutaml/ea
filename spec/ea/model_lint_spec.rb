# frozen_string_literal: true

require "spec_helper"
require "ea/model_lint"

RSpec.describe Ea::ModelLint do
  let(:document) do
    model_document(
      packages: [
        model_package(1, "Model", 0),
        model_package(2, "Alpha", 1),
        model_package(3, "Beta", 1)
      ],
      objects: [
        model_object(10, "Node", 2),
        model_object(11, "Node", 3),
        model_object(12, "Node", 2),
        model_object(13, "Orphan", 99),
        model_object(14, "Tied", 2)
      ],
      attributes: [
        model_attribute(40, 14, "zeta", 1),
        model_attribute(41, 14, "Alpha", 1),
        model_attribute(42, 14, "solo", 0)
      ],
      connectors: [model_connector(50, "Association", 10, 777)]
    )
  end

  let(:report) do
    described_class::Engine.new(document).report(source: "model.qea")
  end

  # The one finding a rule reports for this model.
  def only_finding(rule)
    findings = report.findings_for(rule)
    expect(findings.size).to eq(1)
    findings.first
  end

  it "names the packages a classifier name occurs in" do
    finding = only_finding("duplicate_names")

    expect(finding.severity).to eq("warning")
    expect(finding.element_name).to eq("Node")
    expect(finding.message).to include('"Node" occurs in 2 packages',
                                       "Model::Alpha", "Model::Beta")
  end

  it "names the elements one (package, name) pair resolves to, first one first" do
    finding = only_finding("ambiguous_names")
    ids = %w[C0000010-0000-4000-8000-000000000000
             C0000012-0000-4000-8000-000000000000]

    expect(finding.package).to eq("Model::Alpha")
    expect(finding.message).to include('"Node" names 2 elements',
                                       "offers #{ids.first} first",
                                       ids.last)
  end

  it "lists the attributes that share a position in EA's name order" do
    finding = only_finding("shared_attribute_positions")

    expect(finding.element_name).to eq("Tied")
    expect(finding.message).to include("share position 1",
                                       "Alpha, zeta")
  end

  it "reports an element whose package is not in the model as an error" do
    finding = only_finding("outside_package_tree")

    expect(finding.error?).to be(true)
    expect(finding.element_name).to eq("Orphan")
  end

  it "reports a connector that points at an element the model lacks" do
    finding = only_finding("missing_connector_ends")

    expect(finding.error?).to be(true)
    expect(finding.element_id).to eq("K0000050-0000-4000-8000-000000000000")
    expect(finding.message).to eq(
      "association K0000050-0000-4000-8000-000000000000 " \
      "has no target in the model"
    )
  end

  it "counts errors and warnings over the same findings" do
    expect(report.error_count).to eq(2)
    expect(report.warning_count).to eq(3)
    expect(report.findings.size).to eq(5)
  end

  it "runs only the rules a caller selects" do
    engine = described_class::Engine.new(
      document, rules: [described_class::Rules::DuplicateNames]
    )
    selected = engine.report(source: "model.qea")

    expect(selected.findings.map(&:rule).uniq).to eq(["duplicate_names"])
  end

  describe "serialization and text" do
    it "serializes to JSON through the model" do
      json = JSON.parse(report.to_json)

      expect(json["source"]).to eq("model.qea")
      expect(json["findings"].size).to eq(5)
      by_rule = json["findings"].to_h { |finding| [finding["rule"], finding] }
      orphan = by_rule["outside_package_tree"]
      expect(orphan.keys).to include("rule", "severity", "elementId",
                                     "elementName", "message")
      expect(orphan["severity"]).to eq("error")
      expect(by_rule["ambiguous_names"]["package"]).to eq("Model::Alpha")
    end

    it "renders errors before warnings and a count per rule" do
      text = described_class::TextReporter.new(report).render
      lines = text.lines

      expect(lines.first).to eq("model.qea: 5 finding(s)\n")
      severities = lines.grep(/\A(ERROR|WARNING)/).map(&:strip)
                        .map { |l| l.split.first }
      expect(severities).to eq(%w[ERROR ERROR WARNING WARNING WARNING])
      expect(text).to include("errors: 2, warnings: 3")
      expect(text).to include("ambiguous_names: 1")
    end
  end
end
