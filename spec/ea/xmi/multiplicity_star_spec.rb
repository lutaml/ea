# frozen_string_literal: true

require "spec_helper"

# EA writes an end's multiplicity as free text. A single bound is the upper
# one with one as its lower: `*` is the mandatory many CityGML 3.0 publishes
# as `[1..*]` for its association roles, and `1` is exactly one — never the
# optional `[0..1]` a defaulted lower bound would make it.
#
# Both ends of this fixture's connectors carry no role of their own, so the
# link is nobody's navigable role and lays no row at all; the bounds are read
# off a role-bearing connector in parser_association_cardinality_spec.
RSpec.describe "EA bare * multiplicity" do
  it "lays no class row for ends without a role" do
    doc = Ea.to_uml(fixtures_path("association_multiplicity_star.xmi"))
    class_rows = doc.packages.flat_map { |p| p.classes.to_a }
                       .flat_map { |k| Array(k.associations) }

    expect(class_rows).to be_empty
  end

  it "reads a bare * as the mandatory many 1..* on a role's member end" do
    doc = Ea.to_uml(fixtures_path("association_role_ends.xmi"))
    roles = doc.packages.flat_map { |p| p.classes.to_a }
                .flat_map { |k| Array(k.associations) }

    expect(roles).to include(
      have_attributes(member_end_attribute_name: "relatedTo",
                      member_end_cardinality: have_attributes(min: "1", max: "*"))
    )
  end
end
