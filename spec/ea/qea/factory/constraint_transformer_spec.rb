# frozen_string_literal: true

require "spec_helper"

# An OCL invariant reaches the data dictionary as
# `label: ocl-body`: the klass metadata table prints `constraint.body`
# as the invariant's label and `constraint.definition` as its OCL
# listing. EA stores the label in t_objectconstraint."Constraint" and the
# body, HTML-escaped, in its Notes — the same two fields EA's export
# writes as an `<ownedRule>`'s name and body (see
# parser_constraints_spec for the XMI side). The transformer used to
# derive a label from the body and drop the body altogether.
RSpec.describe Ea::Qea::Factory::ConstraintTransformer do
  let(:database) { Ea::Qea::Database.new("test.qea") }
  let(:transformer) { described_class.new(database) }

  def constraint(label, body, id: 1)
    Ea::Qea::Models::EaObjectConstraint.new(
      constraint_id: id, ea_object_id: 4, constraint: label,
      constraint_type: "OCL", weight: 0.0, status: "Approved", notes: body
    )
  end

  it "labels the invariant with its name and lists its OCL body" do
    uml_constraint = transformer.transform(constraint("lengthOfList", "inv: list-&gt;size() = 16"))

    expect(uml_constraint.name).to eq("lengthOfList")
    expect(uml_constraint.body).to eq("lengthOfList")
    expect(uml_constraint.definition).to eq("inv: list->size() = 16")
  end

  it "keeps an OCL body with many entities and line breaks intact" do
    body = "inv: (points-&gt;notEmpty() and mimeType-&gt;isEmpty()) xor\r\n" \
           "(points-&gt;isEmpty() and mimeType-&gt;notEmpty())"
    uml_constraint = transformer.transform(constraint("inlineOrExternalPointCloud", body))

    expect(uml_constraint.definition)
      .to eq("inv: (points->notEmpty() and mimeType->isEmpty()) xor\n" \
             "(points->isEmpty() and mimeType->notEmpty())")
  end

  it "keeps the constraint's type, weight, status and id" do
    uml_constraint = transformer.transform(constraint("lengthOfList", "inv: x", id: 7))

    expect(uml_constraint.xmi_id).to eq("constraint_7")
    expect(uml_constraint.type).to eq("OCL")
    expect(uml_constraint.weight).to eq("0.0")
    expect(uml_constraint.status).to eq("Approved")
  end

  it "lists no body for a constraint that carries none" do
    uml_constraint = transformer.transform(
      Ea::Qea::Models::EaObjectConstraint.new(
        constraint_id: 2, ea_object_id: 636, constraint: "lower >=0",
        constraint_type: "Invariant", weight: 0.0, status: "Superseeded", notes: nil
      )
    )

    expect(uml_constraint.name).to eq("lower >=0")
    expect(uml_constraint.body).to eq("lower >=0")
    expect(uml_constraint.definition).to be_nil
  end

  it "falls back to the constraint id as the name of a blank label" do
    uml_constraint = transformer.transform(constraint("", nil, id: 5))

    expect(uml_constraint.name).to eq("constraint_5")
  end

  it "returns nil for a nil constraint" do
    expect(transformer.transform(nil)).to be_nil
  end

  it "handles a nil weight" do
    ea_constraint = Ea::Qea::Models::EaObjectConstraint.new(
      constraint_id: 4, ea_object_id: 9, constraint: "count(self.dateOfLastChange) >= 1",
      constraint_type: "Invariant", status: "Approved"
    )

    expect(transformer.transform(ea_constraint).weight).to be_nil
  end

  describe "#transform_collection" do
    it "transforms multiple constraints" do
      ea_constraints = [
        constraint("lengthOfList", "inv: list-&gt;size() = 3", id: 1),
        constraint("valueBetween0and1", "inv: p &gt;= 0", id: 2)
      ]

      uml_constraints = transformer.transform_collection(ea_constraints)

      expect(uml_constraints.size).to eq(2)
      expect(uml_constraints.map(&:name)).to eq(%w[lengthOfList valueBetween0and1])
      expect(uml_constraints).to all(be_a(Lutaml::Uml::Constraint))
    end

    it "returns empty array for nil collection" do
      expect(transformer.transform_collection(nil)).to eq([])
    end

    it "returns empty array for empty collection" do
      expect(transformer.transform_collection([])).to eq([])
    end
  end
end

# The same constraint through the lazy drops and the plugin's
# constraint block: no entity may survive to the OCL listing.
RSpec.describe "QEA lazy drops: class constraints" do
  let(:database) { build_parity_database }
  let(:context) { Ea::Qea::LazyDrops.for(database) }

  def klass_drop(name)
    klass = context.class_object_ids.filter_map { |id| context.klass_for(id) }
                                    .find { |k| k.name == name }
    Ea::Xmi::LiquidDrops::KlassDrop.new(klass, nil, context.drop_options)
  end

  it "serves the invariant's label as the body and the OCL as the definition" do
    constraint = klass_drop("CityObjectGroup").constraints.first

    expect(constraint.name).to eq("memberConsistency")
    expect(constraint.body).to eq("memberConsistency")
    expect(constraint.definition)
      .to eq("inv: groupMember->notEmpty() implies parent->notEmpty()")
  end

  it "renders the plugin's constraint block with the OCL decoded" do
    template = <<~LIQUID
      {% if klass.constraints.size > 0 %}
      {% for constraint in klass.constraints %}
      h| Constraint:
      | `{{ constraint.body }}`:

      [source,ocl,%unnumbered]
      ------
      {{ constraint.definition | replace: '|', '\|' }}
      ------
      {% endfor %}
      {% endif %}
    LIQUID

    rendered = Liquid::Template.parse(template).render("klass" => klass_drop("CityObjectGroup"))

    expect(rendered).not_to include("Liquid error")
    expect(rendered).to include("`memberConsistency`:")
    expect(rendered).to include("inv: groupMember->notEmpty() implies parent->notEmpty()")
    expect(rendered).not_to include("&gt;")
  end

  it "keeps the entities of a class definition as the XMI route reads them" do
    expect(klass_drop("CityObjectGroup").definition).to eq("An aggregation of city objects &gt; one.")
  end
end
