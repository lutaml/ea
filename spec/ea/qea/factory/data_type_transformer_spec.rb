# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Qea::Factory::DataTypeTransformer do
  let(:database) { Ea::Qea::Database.new("test.qea") }
  let(:transformer) { described_class.new(database) }

  let(:string_attribute) do
    Ea::Qea::Models::EaObject.new(
      ea_object_id: 7589, name: "StringAttribute", object_type: "DataType",
      ea_guid: "{9BB3BFCF-1A72-42b0-A339-FE3513E2C9EA}",
      note: "A text attribute.\nHolds a string.", package_id: 0
    )
  end

  let(:abstract_generic_attribute) do
    Ea::Qea::Models::EaObject.new(
      ea_object_id: 7702, name: "AbstractGenericAttribute",
      object_type: "DataType",
      ea_guid: "{257BF65A-C52A-482a-990F-3708D7F43F3F}",
      note: "A generic attribute.", package_id: 0
    )
  end

  let(:generalization_connector) do
    Ea::Qea::Models::EaConnector.new(
      connector_id: 8742, connector_type: "Generalization",
      start_object_id: 7589, end_object_id: 7702
    )
  end

  def stub_database(connectors)
    objects = { 7589 => string_attribute, 7702 => abstract_generic_attribute }
    allow(database).to receive(:find_object) { |id| objects[id] }
    allow(database).to receive(:find_package).and_return(nil)
    allow(database).to receive(:connectors_for_object).and_return(connectors)
    allow(database).to receive(:attributes_for_object).and_return([])
    allow_any_instance_of(Ea::Qea::Factory::AssociationBuilder)
      .to receive(:load_association_attributes).and_return([])
  end

  describe "the generalization" do
    it "carries the parent as its general when the data type has one" do
      stub_database([generalization_connector])

      generalization = transformer.transform(string_attribute).generalization

      expect(generalization.general.name).to eq("AbstractGenericAttribute")
      expect(generalization.general.general).to be_nil
      expect(generalization.definition).to eq(string_attribute.note)
    end

    it "stays nil for a root data type" do
      stub_database([])

      expect(transformer.transform(string_attribute).generalization).to be_nil
    end
  end
end
