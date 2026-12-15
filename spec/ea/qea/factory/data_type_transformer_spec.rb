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

  describe "the association-end roles" do
    let(:transaction) do
      Ea::Qea::Models::EaObject.new(
        ea_object_id: 7572, name: "Transaction", object_type: "DataType",
        ea_guid: "{75720000-0000-4000-8000-000000000000}",
        note: "A transaction.", package_id: 0
      )
    end

    let(:abstract_feature_with_lifespan) do
      Ea::Qea::Models::EaObject.new(
        ea_object_id: 7551, name: "AbstractFeatureWithLifespan",
        object_type: "Class",
        ea_guid: "{75510000-0000-4000-8000-000000000000}", package_id: 0
      )
    end

    let(:type_attribute) do
      Ea::Qea::Models::EaAttribute.new(
        id: 1, ea_object_id: 7572, name: "type", pos: 0,
        type: "TransactionTypeValue", lower_bound: "0", upper_bound: "1"
      )
    end

    def role(connector_id, role_name, notes)
      Ea::Qea::Models::EaConnector.new(
        connector_id: connector_id, connector_type: "Association",
        direction: "Source -> Destination", notes: notes,
        ea_guid: "{#{connector_id}0000-0000-4000-8000-000000000000}",
        start_object_id: 7572, end_object_id: 7551, destrole: role_name,
        destcard: "0..1"
      )
    end

    def stub_transaction_database
      allow(database).to receive(:find_object) do |id|
        { 7572 => transaction, 7551 => abstract_feature_with_lifespan }[id]
      end
      allow(database).to receive(:find_package).and_return(nil)
      allow(database).to receive(:connectors_for_object)
        .with(7572)
        .and_return([role(8679, "oldFeature", "The object before."),
                     role(8680, "newFeature", "The object after.")])
      allow(database).to receive(:connectors_for_object)
        .with(7551)
        .and_return([])
      allow(database).to receive(:attributes_for_object)
        .and_return([type_attribute])
    end

    it "appends the roles to the attributes, ordered by name" do
      stub_transaction_database

      attributes = transformer.transform(transaction).attributes

      expect(attributes.map(&:name)).to eq %w[type newFeature oldFeature]
      new_feature = attributes.find { |a| a.name == "newFeature" }
      expect(new_feature.type).to eq("AbstractFeatureWithLifespan")
      expect(new_feature.cardinality.max).to eq("1")
      expect(new_feature.definition).to eq("The object after.")
      expect(new_feature.association).to start_with("EAID_86800000")
    end

    it "lists associations in xmi id order" do
      stub_transaction_database
      allow(database).to receive(:connectors_for_object)
        .with(7572)
        .and_return([role(8680, "newFeature", "The object after."),
                     role(8679, "oldFeature", "The object before.")])

      associations = transformer.transform(transaction).associations

      expect(associations.map(&:member_end_attribute_name))
        .to eq %w[oldFeature newFeature]
    end
  end
end
