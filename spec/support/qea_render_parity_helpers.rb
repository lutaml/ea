# frozen_string_literal: true

# A small model carrying the shapes the CityGML 3.0 render parity was
# lost on: a package stereotyped through t_xref and one through its own
# t_object row, generalizations, role-bearing association ends with
# bare `*` / `1` bounds, entity-escaped role and class notes, and an OCL
# invariant. Every row is a real Ea::Qea::Models instance, which the
# lazy drops and the transformers read exactly as they read a loaded
# .qea.
module QeaRenderParityHelpers
  def parity_guid(prefix, id)
    format("{%s%06d-0000-4000-8000-000000000000}", prefix, id)
  end

  def parity_xmi_id(prefix, id)
    Ea::GuidFormat.ea_guid_to_xmi_id(parity_guid(prefix, id))
  end

  def parity_package(id, name, parent_id, notes: nil)
    Ea::Qea::Models::EaPackage.new(
      package_id: id, name: name, parent_id: parent_id, tpos: id,
      ea_guid: parity_guid("P", id), notes: notes
    )
  end

  # The t_object row mirroring a package: EA keeps a package's applied
  # stereotype on it, matched by ea_guid.
  def parity_package_object(id, name, stereotype: nil)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: 9000 + id, name: name, object_type: "Package",
      package_id: id, ea_guid: parity_guid("P", id), stereotype: stereotype
    )
  end

  def parity_object(id, name, package_id, object_type: "Class", note: nil,
                    stereotype: nil)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: id, name: name, object_type: object_type,
      package_id: package_id, tpos: id, note: note, stereotype: stereotype,
      ea_guid: parity_guid("C", id)
    )
  end

  def parity_connector(id, type, start_id, end_id, **extra)
    Ea::Qea::Models::EaConnector.new(
      connector_id: id, connector_type: type,
      direction: "Source -> Destination",
      start_object_id: start_id, end_object_id: end_id,
      ea_guid: parity_guid("K", id), **extra
    )
  end

  def parity_stereotype_xref(id, client_guid, name)
    Ea::Qea::Models::EaXref.new(
      xref_id: id, name: "Stereotypes", xref_type: "element property",
      visibility: "Public", behavior: "", partition: "0",
      client: client_guid, supplier: "<none>",
      description: "@STEREO;Name=#{name};FQName=CityGML::#{name};@ENDSTEREO;"
    )
  end

  # An OCL invariant as EA stores it: the `Constraint` column is the
  # invariant's label, `Notes` its body, HTML-escaped.
  def parity_constraint(id, object_id, label, body, type: "OCL")
    Ea::Qea::Models::EaObjectConstraint.new(
      constraint_id: id, ea_object_id: object_id, constraint: label,
      notes: body, constraint_type: type, weight: 0.0, status: "Approved"
    )
  end

  # CityObjectGroup generalizes AbstractCityObject (a FeatureType) and
  # lays roles to it — `groupMember`, a bare `*` with a shared source
  # end and its note on the end — to Node (`parent`, `0..1`, an
  # aggregation whose note is on both the end and the connector) and to
  # itself (`relatedTo`, bare `*`). ImplicitGeometry's `referencePoint`
  # is the bare `1` role, its note on the connector. Node generalizes
  # AbstractNode.
  def build_parity_database
    build_test_database(
      packages: [
        parity_package(1, "Model", 0),
        parity_package(2, "CityGML", 1, notes: "Core &amp; thematic modules\n"),
        parity_package(3, "CityObjectGroup", 2),
        parity_package(4, "Versioning", 2)
      ],
      objects: [
        parity_package_object(1, "Model"),
        parity_package_object(2, "CityGML"),
        parity_package_object(3, "CityObjectGroup"),
        parity_package_object(4, "Versioning", stereotype: "ApplicationSchema"),
        parity_object(10, "CityObjectGroup", 3, stereotype: "FeatureType",
                                         note: "An aggregation of city objects &gt; one.\n"),
        parity_object(11, "AbstractCityObject", 2, stereotype: "FeatureType"),
        parity_object(12, "ImplicitGeometry", 4),
        parity_object(13, "GM_Point", 2),
        parity_object(20, "Node", 4),
        parity_object(21, "AbstractNode", 4),
        parity_object(30, "LengthElement", 4, object_type: "DataType")
      ],
      connectors: [
        parity_connector(50, "Generalization", 10, 11),
        parity_connector(51, "Association", 10, 11,
                         destrole: "groupMember", sourcecard: "*", destcard: "*",
                         sourceisaggregate: 1,
                         destrolenote: "Relates to the city objects that are " \
                                       "part of the CityObjectGroup."),
        parity_connector(52, "Aggregation", 10, 20,
                         sourcerole: "group", destrole: "parent",
                         sourcecard: "*", destcard: "0..1",
                         notes: "The node's parent.\n",
                         destrolenote: "Belongs to &gt; one group.\n",
                         sourcerolenote: "The &gt; one group it belongs to.\n"),
        parity_connector(53, "Generalization", 20, 21),
        parity_connector(54, "Association", 10, 10,
                         destrole: "relatedTo", sourcecard: "*", destcard: "*",
                         destrolenote: "Relates other city objects -&gt; to " \
                                       "the city object &amp; back."),
        parity_connector(55, "Association", 12, 13,
                         destrole: "referencePoint", sourcecard: "*", destcard: "1",
                         notes: "Relates to a 3D Point geometry &amp; its srs.\n"),
        parity_connector(56, "Association", 12, 21,
                         destrole: "ade", sourcecard: "0..*"),
        parity_connector(57, "Generalization", 30, 20)
      ],
      object_constraints: [
        parity_constraint(1, 10, "memberConsistency",
                          "inv: groupMember-&gt;notEmpty() implies " \
                          "parent-&gt;notEmpty()")
      ],
      xrefs: [
        parity_stereotype_xref(1, parity_guid("P", 3), "ApplicationSchema")
      ]
    )
  end
end

RSpec.configure do |config|
  config.include QeaRenderParityHelpers
end
