# frozen_string_literal: true

# Rows for a small EA project, and the canonical document the model
# lint and diff read. Ids follow EA's own conventions so the canonical
# adapters normalize them the way they do for a real file.
module ModelToolingHelper
  def model_package(id, name, parent_id)
    Ea::Qea::Models::EaPackage.new(
      package_id: id, name: name, parent_id: parent_id, tpos: 0,
      ea_guid: "{P#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def model_object(id, name, package_id, type: "Class", note: nil)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: id, name: name, object_type: type,
      package_id: package_id, tpos: id, note: note,
      ea_guid: "{C#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def model_attribute(id, owner, name, pos, type: "String",
                      lower: "0", upper: "1")
    Ea::Qea::Models::EaAttribute.new(
      id: id, ea_object_id: owner, name: name, pos: pos, type: type,
      lowerbound: lower, upperbound: upper,
      ea_guid: "{A#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def model_connector(id, type, start_id, end_id)
    Ea::Qea::Models::EaConnector.new(
      connector_id: id, connector_type: type,
      direction: "Source -> Destination",
      start_object_id: start_id, end_object_id: end_id,
      ea_guid: "{K#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  # @param collections [Hash] the QEA tables
  # @return [Ea::Model::Document]
  def model_document(collections)
    Ea::Sources::Qea::Adapter.new(build_test_database(collections)).to_document
  end
end

RSpec.configure do |config|
  config.include ModelToolingHelper
end
