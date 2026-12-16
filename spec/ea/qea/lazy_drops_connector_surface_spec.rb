# frozen_string_literal: true

require "spec_helper"

# Issue #488: the association sub-rows of the klass templates read a
# connector's ends through ConnectorDrop / SourceTargetDrop — the end's
# role, its element, its bounds and its own note. The QEA lookup served
# only the end's id, so every one of those cells rendered
# "Liquid error: internal". The surface below is the one the XMI-shaped
# drops consume, answered from t_connector's own columns as an EA export
# writes them on the `<source>`/`<target>` elements.
RSpec.describe "QEA lazy drops: association connector surface" do
  let(:database) { build_parity_database }
  let(:context) { Ea::Qea::LazyDrops.for(database) }
  let(:options) { context.drop_options }

  def klass_drop(name)
    klass = context.class_object_ids.filter_map { |id| context.klass_for(id) }
                                    .find { |k| k.name == name }
    Ea::Xmi::LiquidDrops::KlassDrop.new(klass, nil, options)
  end

  def association_row(drop, role)
    drop.associations.find { |assoc| assoc.member_end_attribute_name == role }
  end

  it "serves the connector's EA type and direction" do
    connector = association_row(klass_drop("CityObjectGroup"), "groupMember").connector

    expect(connector.type).to eq("Association")
    expect(connector.ea_type).to eq("Association")
    expect(connector.direction).to eq("Source -> Destination")
  end

  it "serves each end's element, role, bounds, aggregation and note" do
    connector = association_row(klass_drop("CityObjectGroup"), "groupMember").connector

    expect(connector.source.idref).to eq(parity_xmi_id("C", 10))
    expect(connector.source.name).to be_nil
    expect(connector.source.type).to eq("CityObjectGroup")
    expect(connector.source.multiplicity).to eq("*")
    expect(connector.source.aggregation).to eq("shared")
    expect(connector.source.documentation).to be_nil

    expect(connector.target.idref).to eq(parity_xmi_id("C", 11))
    expect(connector.target.name).to eq("groupMember")
    expect(connector.target.type).to eq("AbstractCityObject")
    expect(connector.target.multiplicity).to eq("*")
    expect(connector.target.aggregation).to eq("none")
    expect(connector.target.documentation)
      .to eq("Relates to the city objects that are part of the CityObjectGroup.")
  end

  it "serves a bare bound and a range as the export writes them" do
    bare = association_row(klass_drop("ImplicitGeometry"), "referencePoint").connector
    expect(bare.target.multiplicity).to eq("1")
    expect(bare.target.aggregation).to eq("none")

    range = association_row(klass_drop("CityObjectGroup"), "parent").connector
    expect(range.source.multiplicity).to eq("*")
    expect(range.target.multiplicity).to eq("0..1")
  end

  it "serves no multiplicity for an end EA leaves bare" do
    # `ade` carries a role and no card at all.
    connector = association_row(klass_drop("ImplicitGeometry"), "ade").connector

    expect(connector.target.multiplicity).to be_nil
    expect(connector.target.name).to eq("ade")
  end

  it "keeps the HTML entities of an end's note as the XMI route reads them" do
    connector = association_row(klass_drop("CityObjectGroup"), "relatedTo").connector

    expect(connector.target.documentation)
      .to eq("Relates other city objects -&gt; to the city object &amp; back.")
  end

  it "serves the end element's stereotype" do
    connector = association_row(klass_drop("CityObjectGroup"), "groupMember").connector

    expect(connector.target.stereotype).to eq("FeatureType")
  end

  it "recognizes both ends of a connector" do
    connector = association_row(klass_drop("CityObjectGroup"), "groupMember").connector

    expect(connector.recognized?).to be(true)
    expect(options[:id_name_mapping])
      .to include(parity_xmi_id("C", 11) => "AbstractCityObject")
  end

  it "serves a generalization connector's ends as the export writes them" do
    # A generalization has no role and no bounds: bare ends.
    connector = context.lookup.fetch_connector(parity_xmi_id("K", 50))
    drop = Ea::Xmi::LiquidDrops::ConnectorDrop.new(connector, options)

    expect(drop.type).to eq("Generalization")
    expect(drop.source.type).to eq("CityObjectGroup")
    expect(drop.target.type).to eq("AbstractCityObject")
    expect(drop.source.name).to be_nil
    expect(drop.source.multiplicity).to be_nil
    expect(drop.target.documentation).to be_nil
    expect(drop.recognized?).to be(true)
  end

  # The association block of the plugin's _packages_class.liquid, whose
  # sub-rows read the whole connector surface.
  ASSOCIATION_BLOCK = <<~LIQUID
    {% assign aggregations = klass.associations | where: "member_end_type", "aggregation" %}
    {% if aggregations.size > 0 %}
    {% for assoc in aggregations %}

    {% assign member_end_documentation_size = assoc.member_end.definition | size %}
    {% capture member_end_documentation %}{% if member_end_documentation_size > 0 %}{{ assoc.member_end.definition }}{% else %}(none){% endif %}{% endcapture %}

    2+| {{ assoc.member_end }}
    2+| {{ assoc.member_end_attribute_name }}
    3+| {{ member_end_documentation | html2adoc }}

    {% if assoc.connector && assoc.connector.source %}
    {% assign source_name_size = assoc.connector.source.name | size %}
    {% capture source_name %}{% if source_name_size > 0 %}{{ assoc.connector.source.name }}{% else %}(self){% endif %}{% endcapture %}
    {% assign source_documentation_size = assoc.connector.source.documentation | size %}
    {% capture source_documentation %}{% if source_documentation_size > 0 %}{{ assoc.connector.source.documentation }}{% else %}(none){% endif %}{% endcapture %}
    {% assign source_multiplicity_size = assoc.connector.source.multiplicity | size %}
    {% capture source_multiplicity %}{% if source_multiplicity_size > 0 %}[{{ assoc.connector.source.multiplicity }}]{% else %}[none]{% endif %}{% endcapture %}

    2+| source:{{ source_name }} {{ source_multiplicity }}
    2+| {{ assoc.connector.source.type }}
    3+| {{ source_documentation | html2adoc }}
    {% endif %}

    {% if assoc.connector && assoc.connector.target %}
    {% assign target_name_size = assoc.connector.target.name | size %}
    {% capture target_name %}{% if target_name_size > 0 %}{{ assoc.connector.target.name }}{% else %}(self){% endif %}{% endcapture %}
    {% assign target_documentation_size = assoc.connector.target.documentation | size %}
    {% capture target_documentation %}{% if target_documentation_size > 0 %}{{ assoc.connector.target.documentation }}{% else %}(none){% endif %}{% endcapture %}
    {% assign target_multiplicity_size = assoc.connector.target.multiplicity | size %}
    {% capture target_multiplicity %}{% if target_multiplicity_size > 0 %}[{{ assoc.connector.target.multiplicity }}]{% else %}[none]{% endif %}{% endcapture %}

    2+| target:{{ target_name }} {{ target_multiplicity }}
    2+| {{ assoc.connector.target.type }}
    3+| {{ target_documentation | html2adoc }}
    {% endif %}

    {% endfor %}
    {% else %}
    h| Associations 7+| (none)
    {% endif %}
  LIQUID

  it "renders the klass template's association sub-rows without a Liquid error" do
    rendered = Liquid::Template.parse(ASSOCIATION_BLOCK)
                                  .render("klass" => klass_drop("CityObjectGroup"))

    expect(rendered).not_to include("Liquid error")
    expect(rendered).to include("source:group [*]")
    expect(rendered).to include("The &gt; one group it belongs to.")
    expect(rendered).to include("CityObjectGroup")
    expect(rendered).to include("(none)")
    expect(rendered).to include("target:parent [0..1]")
    expect(rendered).to include("Node")
    expect(rendered).to include("Belongs to &gt; one group.")
  end

  it "lists a class's superclasses through the template's inheritance filter" do
    template = <<~LIQUID
      {% assign inherited = klass.associations | where: "member_end_type", "inheritance" %}
      {% if inherited.size > 0 %}
      Inherits from: {{ inherited | map: 'member_end' | join: ", " }}
      {% endif %}
    LIQUID

    rendered = Liquid::Template.parse(template)
                               .render("klass" => klass_drop("CityObjectGroup"))

    expect(rendered).not_to include("Liquid error")
    expect(rendered).to include("Inherits from: AbstractCityObject")
  end
end
