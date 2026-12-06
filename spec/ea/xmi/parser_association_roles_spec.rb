# frozen_string_literal: true

require "spec_helper"
require "lutaml/uml"
require "ea/xmi"

# An association names its ends' roles the way EA records them: the
# classifier's property whose type is the far end. The connector end's
# own name is its element's name, which is not the role.
RSpec.describe Ea::Xmi::Parser do
  def associations_in(path)
    root = Xmi::Sparx::Root.parse_xml(File.read(path))
    document = described_class.new.parse(root)
    rows = {}
    walk = lambda do |packages|
      packages.each do |package|
        package.classes.to_a.each do |klass|
          (klass.associations || []).each do |association|
            rows.store("#{association.owner_end} -> #{association.member_end}",
                       association)
          end
        end
        walk.call(package.packages.to_a)
      end
    end
    walk.call(document.packages)
    rows
  end

  it "reads a role off the owning classifier's property for the association" do
    rows = associations_in(fixtures_path("address_overlap_30d62231.xmi"))
    association = rows.fetch("_AbstractBridge -> Address")

    expect(association.member_end_attribute_name).to eq("address")
    expect(association.owner_end_attribute_name).to be_nil
  end

  it "takes an association's bounds off the UML end when the connector end has none" do
    rows = associations_in(fixtures_path("address_overlap_30d62231.xmi"))
    cardinalities = rows.values.filter_map(&:member_end_cardinality)
    bounds = (cardinalities.map(&:min) + cardinalities.map(&:max)).compact

    expect(bounds).not_to be_empty
    expect(bounds).to all(be_a(String))
  end
end
