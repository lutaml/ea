# frozen_string_literal: true

require "spec_helper"

# The "Definition" cell of an association row is the note of the role it
# names. EA lets a user write it in two places — on the connector's end
# (DestRoleNote / SourceRoleNote) or on the connector itself — and its
# export writes the end's note on the `<source>`/`<target>` element and
# the connector's on the connector. The XMI route reads the member end's
# own note first and the connector's as the fallback; CityGML 3.0 puts
# every role definition on the end ("Relates to the city objects that
# are part of the CityObjectGroup."), so a reader of the connector note
# alone lays every row without its definition.
RSpec.describe "QEA association row definitions" do
  let(:database) { build_parity_database }
  let(:builder) { Ea::Qea::Factory::AssociationBuilder.new(database) }

  def klass_named(name)
    object = database.objects.all.find { |o| o.name == name && o.uml_class? }
    Ea::Qea::Factory::ClassTransformer.new(database).transform(object)
  end

  def row_named(klass, role)
    klass.associations.find { |a| a.member_end_attribute_name == role }
  end

  it "takes the definition from the member end's own note" do
    row = row_named(klass_named("CityObjectGroup"), "groupMember")

    expect(row.definition)
      .to eq("Relates to the city objects that are part of the CityObjectGroup.")
  end

  it "prefers the member end's note over the connector's" do
    row = row_named(klass_named("CityObjectGroup"), "parent")

    expect(row.definition).to eq("Belongs to &gt; one group.")
  end

  it "falls back to the connector's note when the end carries none" do
    row = row_named(klass_named("ImplicitGeometry"), "referencePoint")

    expect(row.definition).to eq("Relates to a 3D Point geometry &amp; its srs.")
  end

  it "lays no definition where neither carries a note" do
    expect(row_named(klass_named("ImplicitGeometry"), "ade").definition).to be_nil
  end

  it "reads the source end's note for the role the connector's start names" do
    # The `parent` connector names its start role `group`, so Node's row
    # back to CityObjectGroup takes its definition from the source end.
    row = row_named(klass_named("Node"), "group")

    expect(row.member_end).to eq("CityObjectGroup")
    expect(row.definition).to eq("The &gt; one group it belongs to.")
  end

  # A role's attribute row is a property of the class, and the XMI route
  # reads a property's definition off the connector alone; the end's note
  # is the association row's. Both routes keep the two apart.
  it "gives the role's attribute row the connector's note, not the end's" do
    klass = klass_named("CityObjectGroup")
    attributes = klass.generalization.assoc_props.to_h { |attr| [attr.name, attr.definition] }

    expect(attributes["parent"]).to eq("The node's parent.")
    expect(attributes["groupMember"]).to be_nil
  end

  it "keeps the entities of the connector note an attribute row carries" do
    attribute = klass_named("ImplicitGeometry").generalization.assoc_props
                                          .find { |attr| attr.name == "referencePoint" }

    expect(attribute.definition).to eq("Relates to a 3D Point geometry &amp; its srs.")
  end

  it "keeps the entities of an end's note" do
    row = row_named(klass_named("CityObjectGroup"), "relatedTo")

    expect(row.definition).to eq("Relates other city objects -&gt; to the city object &amp; back.")
  end

  # The two lookups the XMI-shaped readers compose the same way: an
  # end's own note, and the connector's as its fallback.
  it "serves the end's note and the connector's note as separate lookups" do
    context = Ea::Qea::LazyDrops.for(database)
    lookup = context.lookup

    expect(lookup.fetch_definition_node_value(parity_xmi_id("K", 51), "target"))
      .to eq("Relates to the city objects that are part of the CityObjectGroup.")
    expect(lookup.lookup_assoc_def(parity_xmi_id("K", 51))).to be_nil

    expect(lookup.fetch_definition_node_value(parity_xmi_id("K", 55), "target")).to be_nil
    expect(lookup.lookup_assoc_def(parity_xmi_id("K", 55)))
      .to eq("Relates to a 3D Point geometry &amp; its srs.")
    expect(lookup.fetch_definition_node_value(parity_xmi_id("K", 55), "source")).to be_nil
  end
end
