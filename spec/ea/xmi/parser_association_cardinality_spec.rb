# frozen_string_literal: true

require "spec_helper"
require "lutaml/uml"
require "ea/xmi"

# EA writes an end's multiplicity as free text on the connector end: a
# range ("0..1") or a single bound. A single bound is both bounds — "1" is
# exactly one, and "*" is EA's shorthand for the mandatory many ("1..*")
# that CityGML 3.0 publishes for its association roles.
RSpec.describe Ea::Xmi::Parser do
  def document
    described_class.parse(fixtures_path("association_role_ends.xmi"))
  end

  def owner
    document.packages.flat_map { |p| p.classes.to_a }.find { |k| k.name == "Owner" }
  end

  it "reads a bare 1 as exactly one, not as optional" do
    peer = owner.associations.find { |a| a.member_end_attribute_name == "peer" }

    expect([peer.member_end_cardinality.min, peer.member_end_cardinality.max])
      .to eq(%w[1 1])
  end

  it "reads a bare * as the mandatory many 1..*" do
    related = owner.associations.find { |a| a.member_end_attribute_name == "relatedTo" }

    expect([related.member_end_cardinality.min, related.member_end_cardinality.max])
      .to eq(%w[1 *])
  end
end
