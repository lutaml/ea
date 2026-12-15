# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Qea::LazyDrops do
  def package(id, name, parent_id, tpos: nil)
    Ea::Qea::Models::EaPackage.new(
      package_id: id, name: name, parent_id: parent_id, tpos: tpos,
      ea_guid: "{P#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def klass(id, name, package_id, tpos: nil)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: id, name: name, object_type: "Class", package_id: package_id,
      tpos: tpos, ea_guid: "{C#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  # Two packages share the name "Geometric primitive": the one under
  # 3D都市モデル was created last (higher ids), yet EA's tree puts it first
  # because 3D都市モデル has no tree position and the ISO packages do.
  let(:database) do
    build_test_database(
      packages: [
        package(2, "Model", 0, tpos: nil),
        package(847, "3D都市モデル", 2, tpos: nil),
        package(921, "空間スキーマ", 847, tpos: 0),
        package(924, "Geometric primitive", 921, tpos: 0),
        package(15, "ISO TC211", 2, tpos: 4),
        package(189, "ISO 19107", 15, tpos: 1),
        package(193, "Geometric primitive", 189, tpos: 1),
        package(6, "Building", 847, tpos: 1)
      ],
      objects: [
        klass(8903, "GM_Point", 924),
        klass(931, "GM_Point", 193),
        klass(39, "BuildingRoom", 6, tpos: 24),
        klass(37, "Building", 6, tpos: 10),
        klass(700, "alpha", 924),
        klass(701, "Zebra", 924)
      ]
    )
  end

  let(:context) { described_class.for(database) }

  it "lists a package's elements in tree order and the unpositioned ones by name" do
    names = context.class_object_ids.map { |id| database.find_object(id).name }
    expect(names.first(6)).to eq %w[alpha GM_Point Zebra Building BuildingRoom GM_Point]
  end

  it "offers the same-named element the XMI document order offers first" do
    record = context.xmi_index.find_packaged_by_name_and_types("GM_Point", ["uml:Class"])
    expect(record.id).to eq(context.object_xmi_id(database.find_object(8903)))
  end

  it "orders a package's elements as EA's XMI export writes them" do
    package = Ea::Qea::LazyDrops::LazyPackage.new(context, database.find_package(924))

    expect(package.classes.map(&:name)).to eq %w[alpha GM_Point Zebra]
  end

  it "carries with_assoc in the drop options, as the XMI loader does" do
    expect(context.drop_options[:with_assoc]).to be(true)
  end
end
