# frozen_string_literal: true

require "spec_helper"

# A generalization is a classifier's own relationship to its superclass:
# the data-dictionary templates read it off `klass.associations` with
# `where: "member_end_type", "inheritance"` and link `member_end` through
# `member_end_xmi_id`. In the QEA it is the Generalization connector
# whose start is the class, so the class transformer lays one row per
# such connector — as the XMI parser does for the export's `<links>`
# entries (see parser_generalization_associations_spec).
RSpec.describe "QEA class inheritance association rows" do
  let(:database) { build_parity_database }
  let(:transformer) { Ea::Qea::Factory::ClassTransformer.new(database) }

  def klass_named(name)
    object = database.objects.all.find { |o| o.name == name && o.uml_class? }
    transformer.transform(object)
  end

  def inheritance_rows(klass)
    klass.associations.select { |a| a.member_end_type == "inheritance" }
  end

  it "lists a subclass's generalization as an inheritance association" do
    rows = inheritance_rows(klass_named("CityObjectGroup"))

    expect(rows.size).to eq(1)
    expect(rows.first.member_end).to eq("AbstractCityObject")
    expect(rows.first.member_end_xmi_id).to eq(parity_xmi_id("C", 11))
    expect(rows.first.owner_end).to eq("CityObjectGroup")
    expect(rows.first.owner_end_xmi_id).to eq(parity_xmi_id("C", 10))
    expect(rows.first.xmi_id).to eq(parity_xmi_id("K", 50))
  end

  it "keeps the inheritance row free of association-end detail" do
    row = inheritance_rows(klass_named("CityObjectGroup")).first

    expect(row.member_end_attribute_name).to be_nil
    expect(row.member_end_cardinality).to be_nil
    expect(row.definition).to be_nil
  end

  it "emits only the outgoing generalization, so a superclass lists none" do
    expect(inheritance_rows(klass_named("AbstractCityObject"))).to be_empty
  end

  it "walks a chain of generalizations one superclass per class" do
    expect(inheritance_rows(klass_named("Node")).map(&:member_end)).to eq(["AbstractNode"])
  end

  it "keeps the generalization and its association generalization" do
    klass = klass_named("CityObjectGroup")

    expect(klass.generalization.general.name).to eq("AbstractCityObject")
    expect(klass.association_generalization.map(&:general))
      .to eq([parity_xmi_id("C", 11)])
  end

  it "lays the association rows first and the inheritance rows after them" do
    roles = klass_named("CityObjectGroup").associations.map do |assoc|
      [assoc.member_end_type, assoc.member_end_attribute_name]
    end

    expect(roles.last).to eq(["inheritance", nil])
    expect(roles.first).to eq(["association", "groupMember"])
  end

  # The published dictionary lists a data type's superclass as "None" and
  # reads a data type's parent through its `generalization` instead.
  it "leaves a data type's parent off its association rows" do
    data_type = Ea::Qea::Factory::DataTypeTransformer.new(database)
                                              .transform(database.objects.find(30))

    expect(data_type.associations).to be_empty
    expect(data_type.generalization.general.name).to eq("Node")
  end

  it "presents the inheritance row to a template through the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    klass = context.class_object_ids.filter_map { |id| context.klass_for(id) }
                                    .find { |k| k.name == "CityObjectGroup" }
    drop = Ea::Xmi::LiquidDrops::KlassDrop.new(klass, nil, context.drop_options)
    rows = drop.associations.select { |a| a.member_end_type == "inheritance" }

    expect(rows.map(&:member_end)).to eq(["AbstractCityObject"])
    expect(rows.map(&:member_end_xmi_id)).to eq([parity_xmi_id("C", 11)])
  end

  # The publication's "Subclass of" cell, from the plugin's
  # _packages_data_dictionary_class.liquid.
  it "renders the superclass link the data dictionary lists" do
    template = <<~LIQUID
      {% assign inheritance = klass.associations | where: "member_end_type", "inheritance" %}
      {% for assoc in inheritance %}<<section-{{ assoc.member_end_xmi_id }},{{ assoc.member_end }}>>{% endfor %}
    LIQUID
    context = Ea::Qea::LazyDrops.for(database)
    klass = context.class_object_ids.filter_map { |id| context.klass_for(id) }
                                    .find { |k| k.name == "CityObjectGroup" }
    drop = Ea::Xmi::LiquidDrops::KlassDrop.new(klass, nil, context.drop_options)

    rendered = Liquid::Template.parse(template).render("klass" => drop).strip

    expect(rendered).not_to include("Liquid error")
    expect(rendered).to eq("<<section-#{parity_xmi_id('C', 11)},AbstractCityObject>>")
  end
end
