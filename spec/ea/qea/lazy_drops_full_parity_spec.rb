# frozen_string_literal: true

require "spec_helper"

# The QEA lazy drops and the XMI route must present the same element to a
# table template: same definition, same supertype, same attributes in the same
# order with the same cardinalities and definitions, and the same association
# roles. Each shape that once drifted between the routes is in the fixture:
# a reflexive association, a data type with a parent, a data type with an
# association role, two attributes sharing a position, notes ending in a
# newline, and two same-named classes under two same-named packages.
RSpec.describe "QEA lazy drops and the XMI route" do
  def package(id, name, parent_id, tpos)
    Ea::Qea::Models::EaPackage.new(
      package_id: id, name: name, parent_id: parent_id, tpos: tpos,
      ea_guid: "{P#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def object(id, name, type, package_id, tpos, note: nil)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: id, name: name, object_type: type,
      package_id: package_id, tpos: tpos, note: note,
      ea_guid: "{C#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def attribute(id, owner, name, pos, note: nil)
    Ea::Qea::Models::EaAttribute.new(
      id: id, ea_object_id: owner, name: name, pos: pos,
      type: "String", lowerbound: "0", upperbound: "1", notes: note,
      ea_guid: "{A#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def connector(id, type, start_id, end_id, **extra)
    Ea::Qea::Models::EaConnector.new(
      connector_id: id, connector_type: type, direction: "Source -> Destination",
      start_object_id: start_id, end_object_id: end_id,
      ea_guid: "{K#{format("%07d", id)}-0000-4000-8000-000000000000}",
      **extra
    )
  end

  let(:database) do
    build_test_database(
      packages: [
        package(1, "Model", 0, nil),
        package(2, "3D都市モデル", 1, nil),
        package(3, "空間スキーマ", 2, 0),
        package(4, "Geometric primitive", 3, 0),
        package(5, "ISO TC211", 1, 4),
        package(6, "ISO 19107", 5, 1),
        package(7, "Geometric primitive", 6, 1),
        package(8, "Core", 3, 1)
      ],
      objects: [
        object(10, "GM_Point", "Class", 4, 0,
               note: "点型。零次元幾何の基本的な要素。\n"),
        object(11, "GM_Point", "Class", 7, 0,
               note: "GM_Point (Figure 9) is the basic data type.\n"),
        object(20, "Node", "Class", 8, 1, note: "A node.\n"),
        object(21, "AbstractNode", "Class", 8, 2, note: "An abstract node."),
        object(22, "NodeChild", "Class", 8, 3),
        object(23, "Bridge", "Class", 8, 4, note: "A bridge."),
        object(30, "AbstractGenericAttribute", "DataType", 8, 5),
        object(31, "StringAttribute", "DataType", 8, 6,
               note: "A text attribute.\n"),
        object(32, "Transaction", "DataType", 8, 7, note: "A transaction.")
      ],
      attributes: [
        attribute(40, 20, "nodeId", 0, note: "The node's id.\n"),
        attribute(41, 21, "name", 0, note: "The name."),
        attribute(42, 23, "length", 1, note: "The length."),
        attribute(43, 23, "bridgeType", 1, note: "The type."),
        attribute(44, 31, "name", 0),
        attribute(45, 31, "value", 1),
        attribute(46, 32, "type", 0)
      ],
      connectors: [
        connector(50, "Generalization", 22, 21),
        connector(51, "Generalization", 31, 30),
        connector(52, "Association", 20, 20, destrole: "relatedTo",
                                             destcard: "0..*",
                                             notes: "The related node.\n"),
        connector(53, "Association", 21, 20, destrole: "parent",
                                             destcard: "0..1",
                                             notes: "The parent node."),
        connector(54, "Association", 32, 20, destrole: "newFeature",
                                             destcard: "0..1",
                                             notes: "The object after.\n")
      ]
    )
  end

  def attr_row(attr)
    [attr.name, attr.type.to_s, attr.cardinality&.min, attr.cardinality&.max,
     attr.definition]
  end

  def role_row(attr)
    [attr.name, attr.type.to_s, attr.cardinality&.min, attr.cardinality&.max,
     attr.definition, attr.gen_name]
  end

  def class_surface(drop)
    root = drop.generalization || drop
    {
      definition: root.definition,
      stereotype: root.stereotype,
      supertype: drop.generalization&.general&.name,
      inherited: (drop.generalization&.inherited_props || []).map { |a| attr_row(a) },
      owned: (root.owned_props || []).map { |a| attr_row(a) }
    }
  end

  def class_roles(drop)
    root = drop.generalization || drop
    {
      inherited_roles: (drop.generalization&.inherited_assoc_props || []).map { |a| role_row(a) },
      roles: (root.assoc_props || []).map { |a| role_row(a) }
    }
  end

  def data_type_surface(drop)
    {
      definition: drop.definition,
      supertype: drop.generalization&.general&.name,
      attributes: drop.attributes.map { |a| attr_row(a) }
    }
  end

  def xmi_drops
    xml = Ea::Transformers.qea_to_xmi(database)
    root = Ea::Xmi::Parser.new.serialize_to_liquid(
      Xmi::Sparx::Root.parse_xml(xml)
    )
    classes = {}
    data_types = {}
    walk = lambda do |packages|
      packages.each do |package|
        package.classes&.each { |drop| classes[drop.xmi_id] = drop }
        package.data_types&.each { |drop| data_types[drop.xmi_id] = drop }
        walk.call(package.packages)
      end
    end
    walk.call(root.packages)
    [classes, data_types]
  end

  # The lazy route renders with association-role attributes folded into
  # its drop options; passing the same options to both routes keeps the
  # attribute surfaces comparable.
  def lazy_drop_options(context)
    context.drop_options.merge(with_assoc: false)
  end

  def lazy_class_drops(context)
    context.class_object_ids.filter_map do |object_id|
      klass = context.klass_for(object_id)
      next unless klass

      [klass.xmi_id,
       Ea::Xmi::LiquidDrops::KlassDrop.new(klass, nil, lazy_drop_options(context))]
    end.to_h
  end

  def xmi_class_drops
    classes, = xmi_drops
    classes
  end

  it "presents the same class surface whichever route built the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    xmi_classes, = xmi_drops

    lazy_classes = lazy_class_drops(context)

    expect(lazy_classes.keys).to match_array(xmi_classes.keys)
    lazy_classes.each do |xmi_id, lazy_drop|
      lazy_surface = class_surface(lazy_drop)
      xmi_surface = class_surface(xmi_classes.fetch(xmi_id))
      expect(lazy_surface).to eq(xmi_surface),
                              "class #{xmi_id} diverges between the lazy and " \
                              "the XMI route:\n  lazy: #{lazy_surface.inspect}\n" \
                              "  xmi:  #{xmi_surface.inspect}"
    end
  end

  it "presents the same data type surface whichever route built the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    _, xmi_data_types = xmi_drops

    lazy_data_types = context.data_type_object_ids.filter_map do |object_id|
      data_type = context.data_type_for(object_id)
      next unless data_type

      [data_type.xmi_id,
       Ea::Xmi::LiquidDrops::DataTypeDrop.new(data_type, nil,
                                              lazy_drop_options(context))]
    end.to_h

    expect(lazy_data_types.keys).to match_array(xmi_data_types.keys)
    lazy_data_types.each do |xmi_id, lazy_drop|
      lazy_surface = data_type_surface(lazy_drop)
      xmi_surface = data_type_surface(xmi_data_types.fetch(xmi_id))
      expect(lazy_surface).to eq(xmi_surface),
                              "data type #{xmi_id} diverges between the lazy " \
                              "and the XMI route:\n  lazy: #{lazy_surface.inspect}\n" \
                              "  xmi:  #{xmi_surface.inspect}"
    end
  end

  # The parity of association roles needs the QEA-to-XMI serializer to
  # emit each classifier's association-end attributes (with the connector's
  # role name, cardinality and definition) the way EA's own export does;
  # the serializer emits the ends inside the Association element only, so
  # the XMI route builds no role attributes yet.
  it "presents the same class association roles whichever route built the drops" do
    pending "the serializer does not emit classifier-side association ends (ea#324)"

    context = Ea::Qea::LazyDrops.for(database)
    xmi_classes = xmi_class_drops

    lazy_classes = lazy_class_drops(context)
    expect(lazy_classes.keys).to match_array(xmi_classes.keys)
    lazy_classes.each do |xmi_id, lazy_drop|
      lazy_roles = class_roles(lazy_drop)
      xmi_roles = class_roles(xmi_classes.fetch(xmi_id))
      expect(lazy_roles).to eq(xmi_roles),
                            "class #{xmi_id} roles diverge between the lazy " \
                            "and the XMI route:\n  lazy: #{lazy_roles.inspect}\n" \
                            "  xmi:  #{xmi_roles.inspect}"
    end
  end

  it "presents the same data type association roles whichever route built the drops" do
    pending "the serializer does not emit classifier-side association ends (ea#324)"

    context = Ea::Qea::LazyDrops.for(database)
    _, xmi_data_types = xmi_drops

    context.data_type_object_ids.each do |object_id|
      data_type = context.data_type_for(object_id)
      next unless data_type

      xmi_drop = xmi_data_types.fetch(data_type.xmi_id)
      lazy_roles = (data_type.associations || []).map do |assoc|
        [assoc.member_end_attribute_name, assoc.member_end]
      end
      xmi_roles = (xmi_drop.associations || []).map do |assoc|
        [assoc.member_end_attribute_name, assoc.member_end]
      end
      expect(lazy_roles).to eq(xmi_roles),
                            "data type #{data_type.xmi_id} roles diverge: " \
                            "lazy #{lazy_roles.inspect} xmi #{xmi_roles.inspect}"
    end
  end
end
