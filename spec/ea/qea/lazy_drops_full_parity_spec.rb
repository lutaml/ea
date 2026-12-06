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
        object(32, "Transaction", "DataType", 8, 7, note: "A transaction."),
        object(33, "BridgeKind", "Enumeration", 8, 8)
      ],
      attributes: [
        attribute(40, 20, "nodeId", 0, note: "The node's id.\n"),
        attribute(41, 21, "name", 0, note: "The name."),
        attribute(42, 23, "length", 1, note: "The length."),
        attribute(43, 23, "bridgeType", 1, note: "The type."),
        attribute(44, 31, "name", 0),
        attribute(45, 31, "value", 1),
        attribute(46, 32, "type", 0),
        attribute(47, 33, "truss", 0, note: "A truss bridge.\n"),
        attribute(48, 33, "arch", 1)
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
      stereotype: drop.stereotype,
      supertype: drop.generalization&.general&.name,
      attributes: drop.attributes.map { |a| attr_row(a) }
    }
  end

  def xmi_root
    xml = Ea::Transformers.qea_to_xmi(database)
    Ea::Xmi::Parser.new.serialize_to_liquid(
      Xmi::Sparx::Root.parse_xml(xml)
    )
  end

  def xmi_drops
    classes = {}
    data_types = {}
    enums = {}
    walk = lambda do |packages|
      packages.each do |package|
        package.classes&.each { |drop| classes[drop.xmi_id] = drop }
        package.data_types&.each { |drop| data_types[drop.xmi_id] = drop }
        package.enums&.each { |drop| enums[drop.xmi_id] = drop }
        walk.call(package.packages)
      end
    end
    walk.call(xmi_root.packages)
    [classes, data_types, enums]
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

  it "presents the same class association roles whichever route built the drops" do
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

  it "presents the same enumeration values in order whichever route built the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    _, _, xmi_enums = xmi_drops

    context.enum_object_ids.each do |object_id|
      enum = context.enum_for(object_id)
      lazy_drop = Ea::Xmi::LiquidDrops::EnumDrop.new(enum, context.drop_options)
      xmi_drop = xmi_enums.fetch(enum.xmi_id)
      lazy_values = lazy_drop.values.map { |v| [v.name, v.definition] }
      xmi_values = xmi_drop.values.map { |v| [v.name, v.definition] }
      expect(lazy_values).to eq(xmi_values),
                             "enumeration #{enum.xmi_id} values diverge: " \
                             "lazy #{lazy_values.inspect} xmi #{xmi_values.inspect}"
    end
  end

  it "resolves a same-named element to the same one whichever route answers the lookup" do
    context = Ea::Qea::LazyDrops.for(database)
    parser = Ea::Xmi::Parser.new
    parser.parse(
      Xmi::Sparx::Root.parse_xml(Ea::Transformers.qea_to_xmi(database))
    )

    lazy_record = context.xmi_index.find_packaged_by_name_and_types(
      "GM_Point", ["uml:Class"]
    )
    xmi_element = parser.find_klass_packaged_element("GM_Point")

    expect(lazy_record.id).to eq(xmi_element.id)
  end

  # EA's project-tree order decides which of two same-named elements a
  # lookup offers first, so both routes must list a package's elements
  # and its nested packages in the same order.
  it "offers the elements in the same project-tree order whichever route built the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    ids_for = lambda do |object_ids|
      object_ids.map do |object_id|
        context.object_xmi_id(context.database.find_object(object_id))
      end
    end
    document_order = lambda do |packages, kind|
      packages.flat_map do |package|
        package.public_send(kind).to_a.map(&:xmi_id) +
          document_order.call(package.packages.to_a, kind)
      end
    end
    xmi = xmi_root

    {
      classes: [ids_for.call(context.class_object_ids),
                document_order.call(xmi.packages, :classes)],
      data_types: [ids_for.call(context.data_type_object_ids),
                   document_order.call(xmi.packages, :data_types)],
      enums: [ids_for.call(context.enum_object_ids),
              document_order.call(xmi.packages, :enums)]
    }.each do |kind, (lazy_ids, xmi_ids)|
      expect(lazy_ids).to eq(xmi_ids),
                          "#{kind} order diverges between the lazy and the " \
                          "XMI route:\n  lazy: #{lazy_ids.inspect}\n" \
                          "  xmi:  #{xmi_ids.inspect}"
    end
  end

  # A data type lists its roles among its attributes (EA's export lists
  # them there), so both routes are read with the role-bearing drop
  # options and partitioned by the association each attribute belongs to.
  def data_type_role_rows(drop)
    drop.attributes.select(&:association).map { |a| attr_row(a) }
  end

  def xmi_data_type_drops_with_roles
    parser = Ea::Xmi::Parser.new
    document = parser.parse(
      Xmi::Sparx::Root.parse_xml(Ea::Transformers.qea_to_xmi(database))
    )
    options = {
      with_assoc: true,
      lookup: Ea::Xmi::LookupService.new(parser, nil)
    }
    walk = lambda do |packages|
      packages.each_with_object({}) do |package, drops|
        package.data_types&.each do |data_type|
          drops[data_type.xmi_id] =
            Ea::Xmi::LiquidDrops::DataTypeDrop.new(data_type, nil, options)
        end
        drops.merge!(walk.call(package.packages || []))
      end
    end
    walk.call(document.packages)
  end

  it "presents the same data type association roles whichever route built the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    xmi_data_types = xmi_data_type_drops_with_roles

    context.data_type_object_ids.each do |object_id|
      data_type = context.data_type_for(object_id)
      next unless data_type

      lazy_drop = Ea::Xmi::LiquidDrops::DataTypeDrop.new(
        data_type, nil, context.drop_options
      )
      lazy_roles = data_type_role_rows(lazy_drop)
      xmi_roles = data_type_role_rows(xmi_data_types.fetch(data_type.xmi_id))
      expect(lazy_roles).to eq(xmi_roles),
                            "data type #{data_type.xmi_id} roles diverge: " \
                            "lazy #{lazy_roles.inspect} xmi #{xmi_roles.inspect}"
    end
  end

  # An association object is what the dictionary templates list as a
  # class's or a data type's roles: the same association read from
  # either route must name the same end, role, bounds and note.
  def association_row(association)
    [association.member_end, present(association.member_end_attribute_name),
     present(association.owner_end_attribute_name),
     association.member_end_cardinality&.min,
     association.member_end_cardinality&.max,
     present(association.definition)]
  end

  def present(value)
    return nil if value.nil? || value.strip.empty?

    value.strip
  end

  def associations_by_id(elements)
    elements.each_with_object({}) do |element, rows|
      (element.associations || []).each do |association|
        rows[association.xmi_id] = association_row(association)
      end
    end
  end

  it "presents the same associations whichever route built the drops" do
    context = Ea::Qea::LazyDrops.for(database)
    lazy_elements = context.class_object_ids.map { |id| context.klass_for(id) } +
                    context.data_type_object_ids.map { |id| context.data_type_for(id) }
    lazy_associations = associations_by_id(lazy_elements.compact)

    document = Ea::Xmi::Parser.new.parse(
      Xmi::Sparx::Root.parse_xml(Ea::Transformers.qea_to_xmi(database))
    )
    xmi_elements = []
    walk = lambda do |packages|
      packages.each do |package|
        xmi_elements.concat(package.classes.to_a)
        xmi_elements.concat(package.data_types.to_a)
        walk.call(package.packages.to_a)
      end
    end
    walk.call(document.packages)
    xmi_associations = associations_by_id(xmi_elements)

    expect(lazy_associations).not_to be_empty
    lazy_associations.each do |xmi_id, row|
      expect(xmi_associations).to include(xmi_id),
                                  "association #{xmi_id} is missing on the XMI route"
      expect(row).to eq(xmi_associations.fetch(xmi_id)),
                     "association #{xmi_id} diverges between the lazy and " \
                     "the XMI route:\n  lazy: #{row.inspect}\n" \
                     "  xmi:  #{xmi_associations.fetch(xmi_id).inspect}"
    end
  end
end
