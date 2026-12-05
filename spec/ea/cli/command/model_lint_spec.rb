# frozen_string_literal: true

require "spec_helper"
require "ea/cli"

RSpec.describe Ea::Cli::Command::ModelLint do
  # An export whose one association points at an element it does not
  # contain: the kind of file a content owner wants to be told about.
  BROKEN_EXPORT = <<~XML
    <xmi:XMI xmlns:xmi="http://schema.omg.org/spec/XMI/2.1" xmlns:uml="http://schema.omg.org/spec/UML/2.1">
      <uml:Model xmi:type="uml:Model" xmi:id="model" name="Model">
        <packagedElement xmi:type="uml:Package" xmi:id="package" name="Package">
          <packagedElement xmi:type="uml:Class" xmi:id="class-a" name="A"/>
          <packagedElement xmi:type="uml:Association" xmi:id="link" name="link">
            <memberEnd xmi:idref="class-a"/>
            <memberEnd xmi:idref="EAID_MISSING_0000_4000_8000_000000000000"/>
          </packagedElement>
        </packagedElement>
      </uml:Model>
    </xmi:XMI>
  XML

  let(:qea_path) { fixtures_path("basic.qea") }
  let(:export_path) { File.expand_path("examples/exports/basic/model.xml", Dir.pwd) }

  it "prints one line per finding and a count per rule" do
    output = capture_stdout do
      described_class.new(file: qea_path, rule: "shared").call
    end

    expect(output).to include("basic.qea: 6 finding(s)",
                              "WARNING  shared_attribute_positions",
                              "errors: 0, warnings: 6")
  end

  it "prints JSON for automation" do
    output = capture_stdout do
      described_class.new(file: qea_path, json: true, rule: "duplicate").call
    end
    json = JSON.parse(output)

    expect(json["source"]).to eq(qea_path)
    expect(json["findings"].size).to eq(24)
    expect(json["findings"].map { |finding| finding["rule"] }.uniq)
      .to eq(["duplicate_names"])
  end

  it "prints a table" do
    output = capture_stdout do
      described_class.new(file: qea_path, format: "table", rule: "shared").call
    end

    expect(output).to include("shared_attribute_positions", "Class")
  end

  it "reads an export as well as a project file" do
    output = capture_stdout do
      described_class.new(file: export_path, rule: "duplicate").call
    end

    expect(output).to include("model.xml: ", "finding(s)")
  end

  # The status the command exits with; nil when it returns normally.
  def exit_status_of
    yield
    nil
  rescue SystemExit => e
    e.status
  end

  it "exits 1 when a connector's end is missing" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "broken.xmi")
      File.write(path, BROKEN_EXPORT)

      status = exit_status_of { described_class.new(file: path).call }

      expect(status).to eq(1)
    end
  end

  it "raises FileNotFound for a missing file" do
    expect { described_class.new(file: "/no/such/file.qea").call }
      .to raise_error(Ea::Cli::FileNotFound)
  end
end
