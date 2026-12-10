# frozen_string_literal: true

require "spec_helper"

# The shared walk decisions. Every QEA output shaper inherits these
# answers, so each rule here is pinned at the source: adoption, the
# orphan tail, nesting order, package-level relationships, anchored
# ends. The transformer and factory suites cover the shaped output
# end-to-end; this spec pins the decisions themselves.
RSpec.describe Ea::Qea::Walk::Plan do
  def package(id, name, parent_id:, tpos: nil)
    Ea::Qea::Models::EaPackage.new(
      package_id: id, name: name, parent_id: parent_id, tpos: tpos,
      ea_guid: "{P#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def object(id, name, type, package_id:, tpos: nil, parentid: 0,
             guid: nil)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: id, name: name, object_type: type,
      package_id: package_id, tpos: tpos, parentid: parentid,
      ea_guid: guid || "{C#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  def connector(id, type, start_id, end_id, guid: nil)
    Ea::Qea::Models::EaConnector.new(
      connector_id: id, connector_type: type,
      start_object_id: start_id, end_object_id: end_id,
      ea_guid: guid || "{K#{format("%07d", id)}-0000-4000-8000-000000000000}"
    )
  end

  let(:plan) { described_class.new(database) }

  let(:database) do
    build_test_database(
      packages: [
        package(1, "Root", parent_id: 0, tpos: 1),
        package(2, "Child", parent_id: 1, tpos: 1),
        package(3, "Other", parent_id: 1, tpos: 2)
      ],
      objects: [
        object(10, "Alpha", "Class", package_id: 1, tpos: 1),
        object(11, "Beta", "Class", package_id: 1, tpos: 2, parentid: 10),
        object(12, "Gamma", "DataType", package_id: 1, tpos: 3, parentid: 11),
        object(13, "Enum1", "Enumeration", package_id: 1, tpos: 4),
        object(14, "Lit1", "Class", package_id: 1, tpos: 5, parentid: 13),
        object(15, "Note1", "Note", package_id: 1, tpos: 6),
        object(16, "PkgObj", "Package", package_id: 1, tpos: 7),
        object(17, "Missing", "Class", package_id: 1, tpos: 8, parentid: 999),
        object(18, "CycleA", "Class", package_id: 1, tpos: 9, parentid: 18),
        object(19, "Foreign", "Class", package_id: 2, tpos: 1, parentid: 10),
        object(20, "Same tpos B", "Class", package_id: 3, tpos: 5),
        object(21, "Same tpos A", "Class", package_id: 3, tpos: 5)
      ],
      connectors: [
        connector(50, "Association", 10, 13),
        connector(51, "Dependency", 13, 10),
        connector(52, "Generalization", 12, 10),
        # A second row of connector 50 (different GUID): the walk must
        # emit a connector once however many rows reach it.
        connector(50, "Association", 11, 13,
                  guid: "{K0000000049-0000-4000-8000-000000000000}"),
        connector(54, "Association", 13, 10)
      ]
    )
  end

  describe "#root_packages" do
    it "lists the unpositioned first, alphabetically, then the positioned" do
      root = package(30, "Zeta", parent_id: nil)
      unpositioned = package(31, "Alpha", parent_id: nil)
      db = build_test_database(
        packages: [root, unpositioned, package(1, "Root", parent_id: 0, tpos: 1)]
      )

      expect(described_class.new(db).root_packages.map(&:name))
        .to eq(%w[Alpha Zeta Root])
    end
  end

  describe "#subpackages" do
    it "orders children by tree position, ties by name" do
      db = build_test_database(
        packages: [
          package(1, "Root", parent_id: 0),
          package(2, "Zulu", parent_id: 1, tpos: 5),
          package(3, "Alpha", parent_id: 1, tpos: 5),
          package(4, "Mid", parent_id: 1, tpos: 2)
        ]
      )

      expect(described_class.new(db).subpackages(
        Ea::Qea::Models::EaPackage.new(package_id: 1, name: "Root")
      ).map(&:name)).to eq(%w[Mid Alpha Zulu])
    end
  end

  describe "#classifiers_in" do
    it "emits the non-adopted objects, orphans after the top level" do
      expect(plan.classifiers_in(db_package(1)).map(&:ea_object_id))
        .to eq([10, 13, 14, 17, 18])
    end

    it "excludes notes and package objects" do
      names = plan.classifiers_in(db_package(1)).map(&:name)
      expect(names).not_to include("Note1", "PkgObj")
    end

    it "does not adopt children whose parent is in another package" do
      expect(plan.classifiers_in(db_package(2)).map(&:ea_object_id))
        .to eq([19])
    end
  end

  describe "#inventory_in" do
    it "keeps adopted children in the flat inventory, in tree order" do
      expect(plan.inventory_in(db_package(1)).map(&:ea_object_id))
        .to eq([10, 11, 12, 13, 14, 17, 18])
    end
  end

  describe "#nested_under" do
    it "lists the children that adopted the classifier" do
      parent = db_object(10)
      expect(plan.nested_under(parent).map(&:ea_object_id)).to eq([11])
    end

    it "orders same-position siblings by descending object id" do
      db = build_test_database(
        packages: [package(1, "Root", parent_id: 0)],
        objects: [
          object(10, "Parent", "Class", package_id: 1),
          object(11, "First", "Class", package_id: 1, parentid: 10),
          object(12, "Second", "Class", package_id: 1, parentid: 10)
        ]
      )

      expect(described_class.new(db).nested_under(db_object_from(db, 10))
        .map(&:ea_object_id)).to eq([12, 11])
    end
  end

  describe "#notes_in" do
    it "lists only the note objects" do
      expect(plan.notes_in(db_package(1)).map(&:name)).to eq(["Note1"])
    end
  end

  describe "#relationships_in" do
    it "emits association and dependency connectors in source order" do
      kinds = plan.relationships_in(db_package(1))

      expect(kinds.map { |kind, conn| [kind, conn.connector_id] })
        .to eq([[:association, 50], [:dependency, 51], [:association, 54]])
    end

    it "emits a connector once however many rows reach it" do
      kinds = plan.relationships_in(db_package(1))
      expect(kinds.count { |_, conn| conn.connector_id == 50 }).to eq(1)
    end

    it "does not emit generalizations at package level" do
      kinds = plan.relationships_in(db_package(1))
      expect(kinds.map { |_, conn| conn.connector_id }).not_to include(52)
    end
  end

  describe "#anchored_ends" do
    it "anchors the destination end at the source object and the source end at the destination object" do
      sides = plan.anchored_ends(db_object(10)).map do |conn, side|
        [conn.connector_id, side]
      end

      expect(sides).to eq([[50, :destination], [54, :source]])
    end

    it "anchors both ends of a reflexive connector at the object" do
      db = build_test_database(
        packages: [package(1, "Root", parent_id: 0)],
        objects: [object(10, "Solo", "Class", package_id: 1)],
        connectors: [connector(60, "Association", 10, 10)]
      )

      sides = described_class.new(db).anchored_ends(db_object_from(db, 10))
      expect(sides.map { |_, side| side }).to eq(%i[destination source])
    end

    it "orders ties by connector GUID" do
      db = build_test_database(
        packages: [package(1, "Root", parent_id: 0)],
        objects: [object(10, "Solo", "Class", package_id: 1)],
        connectors: [
          connector(71, "Association", 10, 13,
                    guid: "{K0000000060-0000-4000-8000-000000000000}"),
          connector(70, "Association", 10, 13,
                    guid: "{K0000000059-0000-4000-8000-000000000000}")
        ]
      )

      sides = described_class.new(db).anchored_ends(db_object_from(db, 10))
      expect(sides.map { |conn, _| conn.connector_id }).to eq([70, 71])
    end
  end

  describe "#role_anchors" do
    it "gives the source object the destination end and the destination object the source end" do
      expect(plan.role_anchors(db_object(10)).map do |conn, side|
               [conn.connector_id, side]
             end).to eq([[50, :destination], [54, :source]])
    end

    it "gives a connector's far object the opposite side of the same end" do
      # One entry per connector row reaching the object — a duplicated
      # connector row lists its role twice, as the exports do.
      expect(plan.role_anchors(db_object(13)).map do |conn, side|
               [conn.connector_id, side]
             end).to eq([[54, :destination], [50, :source], [50, :source]])
    end

    it "does not anchor non-association connectors" do
      expect(plan.role_anchors(db_object(13)).map do |conn, _|
               conn.connector_id
             end).not_to include(51)
    end

    it "lists a reflexive connector's role end once" do
      db = build_test_database(
        packages: [package(1, "Root", parent_id: 0)],
        objects: [object(10, "Solo", "Class", package_id: 1)],
        connectors: [connector(60, "Association", 10, 10)]
      )

      roles = described_class.new(db).role_anchors(db_object_from(db, 10))
      expect(roles.map { |_, side| side }).to eq([:destination])
    end
  end

  def db_package(id)
    database.find_package(id)
  end

  def db_object(id)
    database.find_object(id)
  end

  def db_object_from(db, id)
    db.find_object(id)
  end
end
