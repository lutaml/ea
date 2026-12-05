# frozen_string_literal: true

module Ea
  # Shared conversions between Sparx EA GUID strings and XMI
  # identifier strings. No state, no I/O — same input always
  # yields same output.
  #
  # EA stores identifiers as `{ABCD-1234-...}` braced GUID strings.
  # XMI serializations use unbraced, dash→underscore forms prefixed
  # with `EAID_` (most elements) or `EAPK_` (packages at the model
  # root).
  #
  # This module is shared across subsystems:
  # - Transformers::QeaToXmi (XMI export)
  # - Sources::Qea (model import / ID normalization)
  # - Qea::Factory (UML bridge reference resolution)
  #
  # Previously each subsystem had its own inline gsub-based copy
  # with subtle differences. Centralising here ensures one canonical
  # conversion (DRY, MECE).
  module GuidFormat
    # Braces and dashes both become underscores; collapse runs of
    # consecutive underscores so `{AB-CD}` → `AB_CD` (not `_AB_CD_`).
    SEP = /[-{}]/

    module_function

    # @param ea_guid [String, nil] e.g. "{AB-CD-EF}"
    # @param prefix [String] "EAID" (default) or "EAPK"
    # @return [String, nil] e.g. "EAID_AB_CD_EF"
    def ea_guid_to_xmi_id(ea_guid, prefix: "EAID")
      return nil if ea_guid.nil? || ea_guid.empty?

      clean = ea_guid.gsub(SEP, "_").gsub(/_+/, "_").gsub(/\A_/, "").gsub(/_\z/, "")
      "#{prefix}_#{clean}"
    end

    # @param xmi_id [String, nil] e.g. "EAID_AB_CD_EF"
    # @return [String, nil] e.g. "{AB-CD-EF}"
    def xmi_id_to_ea_guid(xmi_id)
      return nil if xmi_id.nil? || xmi_id.empty?

      body = xmi_id.sub(/\A(?:EAID|EAPK)_/, "")
      "{#{body.tr("_", "-")}}"
    end

    # Strip braces from an EA GUID without adding prefix or
    # converting dashes. Used where the caller needs just the
    # bare GUID body (e.g. reference_resolver).
    # @param ea_guid [String, nil]
    # @return [String] e.g. "AB-CD-EF" (dashes preserved)
    def strip_braces(ea_guid)
      return "" if ea_guid.nil?

      ea_guid.to_s.gsub(/[{}]/, "")
    end

    # The identity behind any of EA's spellings of one element's id: an
    # xmi:id (EAID_..., EAPK_...), a braced or a bare GUID. Two reads of
    # one model — a project file and its export — join on this. An id
    # that is not EA-shaped keeps its own spelling, case-insensitively.
    # @param id [String, nil]
    # @return [String] the GUID's hex, e.g. "ABCDEF0123456789ABCDEF0123456789"
    def id_key(id)
      id.to_s.sub(/\A(?:EAID|EAPK)_/i, "").gsub(/[{}\-_]/, "").upcase
    end

    # Build a member-end xmi:id for one side of a connector.
    #
    # Sparx EA's convention: take the connector's GUID, drop the first
    # two hex characters of its first segment, and prepend `src` or
    # `dst`.
    #
    # @param connector_xmi_id [String] e.g. "EAID_AB12CDEF_..."
    # @param side [Symbol] :source or :destination
    # @return [String] e.g. "EAID_src2CDEF_..."
    def connector_end_xmi_id(connector_xmi_id, side:)
      tag = side == :source ? "src" : "dst"
      body = connector_xmi_id.sub(/\A(?:EAID|EAPK)_/, "")
      first_segment, rest = body.split("_", 2)
      trimmed = first_segment.length > 2 ? first_segment[2..] : first_segment
      rest ? "EAID_#{tag}#{trimmed}_#{rest}" : "EAID_#{tag}#{trimmed}"
    end

    # Build the xmi:id for an operation's synthesized return parameter.
    #
    # Sparx EA's convention: take the operation's own id and replace its
    # first GUID segment with `RETURNID`. An id carrying no further
    # segments has nothing to drop, so its only segment is kept. The
    # parameter's ea_guid is the braced form of this id, so callers
    # derive it with {xmi_id_to_ea_guid} rather than spelling the shape
    # a second time.
    #
    # @param operation_xmi_id [String] e.g. "EAID_AB12CDEF_3456_..."
    # @return [String] e.g. "EAID_RETURNID_3456_..."
    def return_parameter_xmi_id(operation_xmi_id)
      body = operation_xmi_id.sub(/\A(?:EAID|EAPK)_/, "")
      "EAID_RETURNID_#{body.split("_", 2).last}"
    end
  end
end
