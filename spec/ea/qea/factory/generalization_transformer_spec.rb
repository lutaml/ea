# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Qea::Factory::GeneralizationTransformer do
  let(:database) { Ea::Qea::Database.new("test.qea") }
  let(:transformer) { described_class.new(database) }

  describe "#transform" do
    it "returns nil for nil input" do
      result = transformer.transform(nil, nil)
      expect(result).to be_nil
    end

    it "returns nil for non-generalization connectors" do
      ea_conn = Ea::Qea::Models::EaConnector.new(
        connector_type: "Association"
      )

      current_obj = Ea::Qea::Models::EaObject.new(
        ea_object_id: 10,
        name: "SomeClass",
        object_type: "Class",
        ea_guid: "{SOME-GUID}"
      )

      result = transformer.transform(ea_conn, current_obj)

      expect(result).to be_nil
    end

    it "transforms EA generalization to UML generalization",
       :aggregate_failures do
      ea_conn = Ea::Qea::Models::EaConnector.new(
        connector_id: 1,
        connector_type: "Generalization",
        start_object_id: 10,
        end_object_id: 20,
        notes: "Inheritance relationship"
      )

      subtype_obj = Ea::Qea::Models::EaObject.new(
        ea_object_id: 10,
        name: "Car",
        object_type: "Class",
        ea_guid: "{CAR-GUID}"
      )

      supertype_obj = Ea::Qea::Models::EaObject.new(
        ea_object_id: 20,
        name: "Vehicle",
        ea_guid: "{VEHICLE-GUID}"
      )

      # The transformer calls find_package for the current object's package_id
      allow(database).to receive(:find_package).and_return(nil)

      # find_object_by_id is inherited from BaseTransformer which calls database.find_object
      allow(database).to receive(:find_object).with(20).and_return(supertype_obj)
      allow(database).to receive(:find_object).with(10).and_return(subtype_obj)

      current_obj = database.find_object(20)
      result = transformer.transform(ea_conn, current_obj)

      expect(result).to be_a(Lutaml::Uml::Generalization)
      expect(result.general_id).to eq("EAID_VEHICLE_GUID")
      expect(result.general_name).to eq("Vehicle")
      expect(result.name).to eq("Vehicle")
      expect(result.type).to eq("uml:Generalization")
      expect(result.has_general).to be true
      expect(result.definition).to eq("Inheritance relationship")
    end

    it "mirrors the owning class's note as the definition" do
      ea_conn = Ea::Qea::Models::EaConnector.new(
        connector_id: 1,
        connector_type: "Generalization",
        start_object_id: 10,
        end_object_id: 20,
        notes: "Inheritance relationship"
      )

      subtype_obj = Ea::Qea::Models::EaObject.new(
        ea_object_id: 10,
        name: "Car",
        object_type: "Class",
        ea_guid: "{CAR-GUID}",
        note: "A road vehicle. +\nSeats passengers."
      )

      allow(database).to receive(:find_package).and_return(nil)
      allow(database).to receive(:find_object).with(10)
                                              .and_return(subtype_obj)

      result = transformer.transform(ea_conn, subtype_obj)

      # The klass-table template resolves the class definition through
      # the generalization, so the owning class's note is the
      # definition; the connector's notes only stand in when the class
      # has none.
      expect(result.definition).to eq(subtype_obj.note)
    end

    it "handles missing supertype" do
      ea_conn = Ea::Qea::Models::EaConnector.new(
        connector_type: "Generalization",
        start_object_id: 10,
        end_object_id: 99
      )

      subtype_obj = Ea::Qea::Models::EaObject.new(
        ea_object_id: 10,
        name: "Subclass",
        object_type: "Class",
        ea_guid: "{SUB-GUID}"
      )

      allow(database).to receive(:find_package).and_return(nil)
      allow(database).to receive(:find_object).with(99).and_return(nil)
      allow(database).to receive(:find_object).with(10).and_return(subtype_obj)

      current_obj = database.find_object(99)
      result = transformer.transform(ea_conn, current_obj)

      expect(result).to be_nil
    end
  end
end
