# frozen_string_literal: true

require "spec_helper"

# An association role's bounds reach a table twice — as the class's
# association row (`member_end_cardinality`) and as the role's attribute
# row among the class's attributes. The association row reads the
# connector end's multiplicity with Ea::Rules::EndMultiplicity; the
# attribute row reads it as EA's XMI export writes the classifier's
# ownedAttribute: a range as written, a bare value as N..N, and a bare
# `*` as an upper-only `*` (0..*).
RSpec.describe "QEA association cardinality parity" do
  let(:database) { build_parity_database }
  let(:builder) { Ea::Qea::Factory::AssociationBuilder.new(database) }

  def klass_named(name)
    object = database.objects.all.find { |o| o.name == name && o.uml_class? }
    Ea::Qea::Factory::ClassTransformer.new(database).transform(object)
  end

  def role_row(klass, role)
    klass.associations.find { |a| a.member_end_attribute_name == role }
  end

  def bounds(cardinality)
    [cardinality&.min, cardinality&.max]
  end

  def connector(id)
    database.connectors.find { |conn| conn.connector_id == id }
  end

  it "reads a bare * on a role's member end as the mandatory many 1..*" do
    expect(bounds(role_row(klass_named("CityObjectGroup"), "groupMember").member_end_cardinality))
      .to eq(%w[1 *])
  end

  it "reads a bare 1 as exactly one, not as optional" do
    expect(bounds(role_row(klass_named("ImplicitGeometry"), "referencePoint").member_end_cardinality))
      .to eq(%w[1 1])
  end

  it "reads a range as written" do
    expect(bounds(role_row(klass_named("CityObjectGroup"), "parent").member_end_cardinality))
      .to eq(%w[0 1])
  end

  it "lays no cardinality on an end EA left bare" do
    expect(role_row(klass_named("ImplicitGeometry"), "ade").member_end_cardinality).to be_nil
  end

  it "gives the role's attribute row the bounds the XMI ownedAttribute carries" do
    attributes = klass_named("CityObjectGroup").generalization.assoc_props
    rows = attributes.to_h { |attr| [attr.name, bounds(attr.cardinality)] }

    expect(rows["groupMember"]).to eq(%w[0 *])
    expect(rows["parent"]).to eq(%w[0 1])
    expect(rows["relatedTo"]).to eq(%w[0 *])
  end

  it "reads the same bounds for the end a data type's association lays" do
    association = Ea::Qea::Factory::AssociationTransformer.new(database)
                                                   .transform(connector(51))

    expect(bounds(association.member_end_cardinality)).to eq(%w[1 *])
  end

  it "reads an owner end's bare * as the mandatory many too" do
    association = Ea::Qea::Factory::AssociationTransformer.new(database)
                                                   .transform(connector(55))

    expect(bounds(association.owner_end_cardinality)).to eq(%w[1 *])
    expect(bounds(association.member_end_cardinality)).to eq(%w[1 1])
  end

  # The same two roles as the XMI fixture association_role_ends.xmi
  # carries: `peer` (bare 1) and a reflexive `relatedTo` (bare *). Both
  # routes must lay the same bounds for them.
  it "reads the same bounds as the XMI route for the same roles" do
    database = build_test_database(
      packages: [parity_package(1, "Root", 0)],
      objects: [parity_object(10, "Owner", 1), parity_object(11, "Peer", 1)],
      connectors: [
        parity_connector(1, "Association", 10, 11, destrole: "peer", destcard: "1"),
        parity_connector(2, "Association", 10, 10, destrole: "relatedTo", destcard: "*")
      ]
    )
    object = database.objects.find(10)
    qea_rows = Ea::Qea::Factory::ClassTransformer.new(database).transform(object)
                                                .associations
    xmi_owner = Ea::Xmi::Parser.parse(fixtures_path("association_role_ends.xmi"))
                               .packages.flat_map { |p| p.classes.to_a }
                               .find { |k| k.name == "Owner" }

    %w[peer relatedTo].each do |role|
      qea = bounds(qea_rows.find { |a| a.member_end_attribute_name == role }&.member_end_cardinality)
      xmi = bounds(xmi_owner.associations.find { |a| a.member_end_attribute_name == role }
                              &.member_end_cardinality)
      expect(qea).to eq(xmi), "role #{role} bounds diverge: qea #{qea.inspect} xmi #{xmi.inspect}"
    end
  end
end
