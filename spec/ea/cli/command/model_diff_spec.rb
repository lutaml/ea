# frozen_string_literal: true

require "spec_helper"
require "ea/cli"

RSpec.describe Ea::Cli::Command::ModelDiff do
  let(:basic_qea) { File.expand_path("examples/qea/basic.qea", Dir.pwd) }
  let(:basic_export) { File.expand_path("examples/exports/basic/model.xml", Dir.pwd) }
  let(:simple_qea) { File.expand_path("examples/qea/simple.qea", Dir.pwd) }

  # The status the command exits with; nil when it returns normally.
  def exit_status_of
    yield
    nil
  rescue SystemExit => e
    e.status
  end

  it "reports a project file and its export as identical" do
    output = capture_stdout do
      described_class.new(old: basic_qea, new: basic_export).call
    end

    expect(output).to include("basic.qea and ")
    expect(output).to include("model.xml are identical")
  end

  it "prints JSON with no changes for identical models" do
    output = capture_stdout do
      described_class.new(old: basic_qea, new: basic_export, json: true).call
    end
    json = JSON.parse(output)

    expect(json["oldSource"]).to eq(basic_qea)
    expect(json["newSource"]).to eq(basic_export)
    expect(json["changes"]).to eq([])
  end

  it "names each difference and exits 1 when two models differ" do
    status = nil
    output = capture_stdout do
      status = exit_status_of do
        described_class.new(old: simple_qea, new: basic_qea).call
      end
    end

    expect(status).to eq(1)
    expect(output).to include("simple.qea -> ")
    expect(output).to match(/^added +class/)
    expect(output).to match(/^removed +class/)
  end

  it "prints a table of the changes" do
    status = nil
    output = capture_stdout do
      status = exit_status_of do
        described_class.new(old: simple_qea, new: basic_qea,
                            format: "table").call
      end
    end

    expect(status).to eq(1)
    expect(output).to include("added")
  end

  it "raises FileNotFound for a missing file" do
    expect { described_class.new(old: "/no/such/a.qea", new: basic_qea).call }
      .to raise_error(Ea::Cli::FileNotFound)
  end
end
