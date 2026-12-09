# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Qea::Factory::GeneralizationBuilder do
  let(:database) { Ea::Qea::Database.new("test.qea") }
  let(:builder) { described_class.new(database) }

  def ea_attribute(id, name, pos)
    Ea::Qea::Models::EaAttribute.new(
      id: id, ea_object_id: 10, name: name, pos: pos,
      type: "String", lower_bound: "1", upper_bound: "1"
    )
  end

  describe "the inherited attribute order" do
    it "keeps the model's position order instead of sorting by name" do
      klass = Ea::Qea::Models::EaObject.new(
        ea_object_id: 10, name: "Zebra", object_type: "Class",
        ea_guid: "{ZEBRA-GUID}", note: "A zebra.", package_id: 0
      )
      connector = Ea::Qea::Models::EaConnector.new(
        connector_id: 1, connector_type: "Generalization",
        start_object_id: 10, end_object_id: 99
      )
      # EA position order, deliberately not alphabetical
      attrs = [ea_attribute(1, "zeta", 0), ea_attribute(2, "alpha", 1),
               ea_attribute(3, "mid", 2)]

      allow(database).to receive(:find_object).with(10).and_return(klass)
      allow(database).to receive(:find_object).with(99).and_return(nil)
      allow(database).to receive(:find_package).and_return(nil)
      allow(database).to receive(:connectors_for_object).and_return([connector])
      allow(database).to receive(:attributes_for_object).and_return(attrs)
      allow_any_instance_of(Ea::Qea::Factory::AssociationBuilder)
        .to receive(:load_association_attributes).and_return([])

      generalization = builder.load_generalization(10)

      expect(generalization).not_to be_nil
      expect(generalization.general_attributes.map(&:name))
        .to eq %w[zeta alpha mid]
    end
  end
end
