# frozen_string_literal: true

require "spec_helper"
require "lutaml/uml"
require "ea/xmi"

# A class's association rows are the roles it navigates to: the data
# dictionary template prints one row per `klass.associations` entry whose
# `member_end_attribute_name` is set, with the member end's multiplicity.
#
# EA lists an association on both participating elements and twice on a
# reflexive one, so the same link reaches this reader from the far end
# too. A far end with no role of its own is the other class's row — its
# name is not a role name here.
RSpec.describe Ea::Xmi::Parser do
  let(:fixture) { fixtures_path("association_role_ends.xmi") }

  def klass_named(document, name)
    document.packages.flat_map { |p| p.classes.to_a }.find { |k| k.name == name }
  end

  it "names a role after the connector end's role" do
    owner = klass_named(described_class.parse(fixture), "Owner")
    peer = owner.associations.find { |a| a.member_end == "Peer" }

    expect(peer.member_end_attribute_name).to eq("peer")
    expect(peer.owner_end_attribute_name).to be_nil
  end

  it "names an association class's role after the classifier's property" do
    owner = klass_named(described_class.parse(fixture), "Owner")
    related = owner.associations.find { |a| a.member_end_attribute_name == "relatedTo" }

    expect(related).not_to be_nil
    expect(related.member_end).to eq("Owner")
  end

  it "lists a reflexive association once" do
    owner = klass_named(described_class.parse(fixture), "Owner")

    expect(owner.associations.size).to eq(2)
    expect(owner.associations.map(&:xmi_id))
      .to match_array(%w[EAID_CONN_1 EAID_CONN_2])
  end

  it "gives the class at the far end no row of its own" do
    peer = klass_named(described_class.parse(fixture), "Peer")

    expect(peer.associations).to be_empty
  end

  it "carries the connector's own note as the row definition" do
    owner = klass_named(described_class.parse(fixture), "Owner")

    expect(owner.associations.map(&:definition))
      .to contain_exactly("Relates a peer.", "Relates a related owner.")
  end

  it "presents the roles and their bounds to a template through the drops" do
    drop = described_class.serialize_to_liquid(fixture)
    owner = drop.packages.first.classes.find { |k| k.name == "Owner" }
    rows = owner.associations.map do |a|
      [a.member_end_attribute_name, a.member_end,
       a.member_end_cardinality.min, a.member_end_cardinality.max]
    end

    expect(rows).to contain_exactly(
      ["peer", "Peer", "1", "1"],
      ["relatedTo", "Owner", "1", "*"]
    )
  end
end
