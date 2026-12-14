# frozen_string_literal: true

require "spec_helper"

# EA writes an association end's multiplicity as free text: a range
# ("0..1"), or a single bound that is the upper one with one as its
# lower. "1" is exactly one, and "*" is EA's shorthand for the mandatory
# many ("1..*") that CityGML 3.0 publishes for its association roles.
# The rule is shared by the XMI route (the connector end's
# `multiplicity` attribute) and the QEA route (t_connector.sourcecard /
# destcard), so both read the same text to the same bounds.
RSpec.describe Ea::Rules::EndMultiplicity do
  it "reads a bare 1 as exactly one, not as optional" do
    expect(described_class.bounds("1")).to eq(min: "1", max: "1")
  end

  it "reads a bare * as the mandatory many 1..*" do
    expect(described_class.bounds("*")).to eq(min: "1", max: "*")
  end

  it "reads a range as written" do
    expect(described_class.bounds("0..1")).to eq(min: "0", max: "1")
    expect(described_class.bounds("1..*")).to eq(min: "1", max: "*")
    expect(described_class.bounds("2..n")).to eq(min: "2", max: "n")
  end

  it "reads no bounds on an end EA leaves bare" do
    expect(described_class.bounds("")).to eq(min: nil, max: nil)
    expect(described_class.bounds("  ")).to eq(min: nil, max: nil)
    expect(described_class.bounds(nil)).to eq(min: nil, max: nil)
  end
end
