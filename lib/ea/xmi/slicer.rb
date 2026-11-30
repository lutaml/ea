# frozen_string_literal: true

require "moxml"
require "stringio"

module Ea
  module Xmi
    # Prunes an EA XMI export to the subgraphs reachable from sets of
    # (package name, element name) pairs, so the existing parse pipeline
    # hydrates small slices instead of the whole export. A plateau-scale
    # export is 98 MB, more than half of it diagram presentation data
    # that no table reads, and materializing the whole Xmi tree plus the
    # Ea graph costs 10+ GB of live objects.
    #
    # The closure is generic: every attribute value that looks like an EA
    # element id (EAID_/EAPK_/EAEM_/EAJava_) found anywhere inside a kept
    # element's subtree keeps the referenced element too, transitively -
    # no XMI semantics are encoded here. Only container tags are
    # membership-gated (packagedElement in the model and in the
    # extension's primitivetypes block, element and connector in the
    # extension); anything nested inside a kept container is copied
    # verbatim. The diagrams section is dropped.
    #
    # The extension's primitivetypes block carries EA's built-in
    # primitive types (gml::LengthType, xs::string and friends) under
    # EAJava_-prefixed ids; a model attribute's <type xmi:idref> points
    # at one of them, so a kept attribute keeps its referenced primitive
    # and the primitive's package wrappers. Dropping the block instead
    # makes sliced parses resolve such attributes to the raw idref,
    # diverging from the whole-load render.
    #
    # `slices` performs one index pass and one write pass and emits one
    # standalone slice per requested group, so each consumer (one macro,
    # one class table) hydrates only its own class's subgraph: the
    # per-parse peak is the size of one slice, not of the export.
    class Slicer
      EA_ID_RE = /\A(?:EAID|EAPK|EAEM|EAJava)_[0-9A-Za-z_]+\z/
      private_constant :EA_ID_RE

      XML_DECL = %(<?xml version="1.0" encoding="UTF-8"?>\n)
      private_constant :XML_DECL

      # SAX passes over ~100 MB EA exports fire millions of events whose
      # per-event strings and hashes outrun the collector (malloc grows
      # for GBs before an automatic cycle). Collect at a fixed event
      # cadence once the malloc budget is blown.
      GC_BUDGET_BYTES = 512 * 1024 * 1024
      private_constant :GC_BUDGET_BYTES

      def self.gc_when_bloated
        GC.start if GC.stat(:malloc_increase_bytes) > GC_BUDGET_BYTES
      end

      # Containers whose membership is gated against the keep set, by
      # document section. umldi:Diagram carries the embedded diagram
      # shapes (tens of MB with waypoints and bounds in an EA export)
      # and is never referenced by table content, so it gates on the
      # keep set as well. The primitivetypes block carries EA's built-in
      # primitive types, which model attributes reference by id; its
      # entries gate on the keep set too, so only referenced ones are
      # kept.
      GATED = {
        model: ["packagedElement", "umldi:Diagram"].freeze,
        elements: ["element"].freeze,
        connectors: ["connector"].freeze,
        primitivetypes: ["packagedElement"].freeze,
        diagrams: ["diagram"].freeze
      }.freeze
      private_constant :GATED

      SECTION_CHILD = {
        "elements" => :elements,
        "connectors" => :connectors,
        "primitivetypes" => :primitivetypes,
        "profiles" => :primitivetypes,
        "diagrams" => :drop
      }.freeze
      private_constant :SECTION_CHILD

      Node = Struct.new(:id, :tag, :xmi_type, :name, :parent_id, :section,
                        :refs, :links_refs, keyword_init: true)

      class << self
        # Single slice for one wanted set, as a string: the in-memory
        # form partial loading consumes.
        # wanted: array of [package_name, element_name]; package may be
        # nil, in which case elements match by name in any package.
        def slice(source, wanted)
          new(source).single(wanted)
        end

        # One index pass, one write pass, one standalone slice per
        # group, returned as strings. groups: hash key => wanted array
        # (same shape as +wanted+ above). Groups whose wanted set
        # matches nothing are skipped entirely, so callers can fall
        # back to the full source for them.
        def slices(source, groups)
          new(source).multi(groups)
        end
      end

      def initialize(source)
        @source = source
        @moxml = Moxml.new(:leptris)
      end

      def single(wanted)
        nodes = index_pass
        keep = closure(nodes, seed_ids(nodes, wanted))
        output = StringIO.new(+"")
        writer = GroupWriter.new([keep], [output])
        @moxml.sax_parse(source_string, writer)
        output.string
      end

      def multi(groups)
        nodes = index_pass
        keeps = []
        keys = []
        groups.each do |key, wanted|
          seeds = seed_ids(nodes, wanted)
          next if seeds.empty?

          keeps << closure(nodes, seeds)
          keys << key
        end
        outputs = keys.map { StringIO.new(+"") }
        @moxml.sax_parse(source_string, GroupWriter.new(keeps, outputs))
        keys.zip(outputs).to_h { |k, o| [k, o.string] }
      end

      private

      # --- pass one: index id-bearing containers and their references --

      class IndexHandler < ::Moxml::SAX::Handler
        # Shared frozen empty for nodes created outside links blocks:
        # links_refs only ever receives appends for the node itself
        # while it opens inside a links block, so a shared empty is
        # safe for every other node (hundreds of thousands of them).
        EMPTY_REFS = [].freeze

        attr_reader :nodes

        def initialize
          @nodes = {}
          @stack = [] # [id_or_nil, shared_refs_array]
          @section = []
          @refs_off = 0
          @events = 0
          @links_depth = 0
          # Interned strings: element tags, xmi:type values, ids,
          # parent ids and refs are all highly repetitive across a
          # large export; pooling replaces per-occurrence fresh
          # strings (hundreds of MB on a 98MB model) with shared
          # frozen copies.
          @strpool = {}
        end

        # Only gated containers become nodes (packagedElement in the
        # model and in the extension's primitivetypes block, element and
        # connector in the extension, and the embedded umldi:Diagram
        # blocks). Other id-bearing elements -
        # `<type xmi:idref>`, `<model package>` and the like - are pure
        # references: recording them as nodes would let a reference
        # define the element's ancestry, so their EA-id values flow into
        # the enclosing container's reference set instead.
        def on_start_element(name, attributes = {}, _namespaces = {})
          Slicer.gc_when_bloated if (@events += 1) % 50_000 == 0
          name = pooled(name)
          @section << section_for(name, @section.last)
          @refs_off += 1 if name == "links"
          @links_depth += 1 if name == "links"
          id = attributes["xmi:id"] || attributes["xmi:idref"]
          is_node = id && GATED.fetch(@section.last, []).include?(name)
          if is_node && (existing = @nodes[id])
            # A container id occurs twice in an EA export: as the model
            # element (uml:Model subtree) and as the extension entry
            # keyed by xmi:idref. Merge so one node carries the model
            # ancestry and both occurrences' references; the entry
            # usually carries the name.
            existing.name ||= attributes["name"]
            existing.xmi_type ||= pooled(attributes["xmi:type"]) if attributes["xmi:type"]
            collect_refs(attributes, existing.refs)
            @stack << [pooled(id), existing.refs]
            return
          end
          # the parent is the nearest id-bearing element already on the
          # stack, so it has to be read before this element is pushed
          parent = nearest_id
          refs = if is_node
                   []
                 else
                   (@stack.last ? @stack.last[1] : [])
                 end
          @stack << [is_node ? pooled(id) : nil, refs]
          unless is_node
            collect_refs(attributes, refs)
            return
          end

          node = Node.new(
            id: id = pooled(id), tag: name,
            xmi_type: attributes["xmi:type"] && pooled(attributes["xmi:type"]),
            name: attributes["name"],
            parent_id: parent, section: @section.last, refs: refs,
            links_refs: @links_depth.positive? ? [] : EMPTY_REFS
          )
          @nodes[id] = node
          collect_refs(attributes, node.refs)
          collect_refs(attributes, node.links_refs) if @links_depth.positive?
          node
        end

        def on_end_element(name)
          @refs_off -= 1 if name == "links"
          @links_depth -= 1 if name == "links" && @links_depth.positive?
          @stack.pop
          @section.pop
        end

        private

        def nearest_id
          @stack.reverse_each do |id, _|
            return id if id
          end
          nil
        end

        def section_for(name, current)
          return :model if name == "uml:Model"
          return :extension if name == "xmi:Extension"

          if current == :extension
            SECTION_CHILD[name] || :drop
          elsif current == :drop
            :drop
          else
            current
          end
        end

        # The links blocks inside extension entries restate every
        # relation's endpoints; the connector records in the connectors
        # section already carry both ends, so collecting from links
        # would pull the endpoint classes of every relation into the
        # closure transitively (half the model per class).
        def collect_refs(attributes, refs)
          return if @refs_off.positive?

          attributes.each_value do |v|
            refs << pooled(v) if v.is_a?(String) && v.match?(EA_ID_RE)
          end
        end

        # One shared frozen copy per distinct string content, stored
        # as both key and value so the pool retains a single string
        # object per entry (a fresh-key + frozen-dup pair would keep
        # every duplicate alive). The pool is write-only per pass;
        # fetch-else-store keeps repeats O(1).
        def pooled(s)
          got = @strpool[s]
          got || begin
            f = -s
            @strpool[f] = f
            f
          end
        end
      end

      def index_pass
        handler = IndexHandler.new
        @moxml.sax_parse(source_string, handler)
        handler.nodes
      end

      def source_string
        case @source
        when IO, StringIO
          @source.read
        else
          s = @source.to_s
          # partial loading hands us the export content itself; a path
          # never starts with markup
          s.lstrip.start_with?("<") ? s : File.read(s)
        end
      end

      # --- closure ------------------------------------------------------

      def closure(nodes, seeds)
        keep = {}
        frontier = seeds.map { |i| [i, false] }
        until frontier.empty?
          id, via_links = frontier.pop
          next if keep[id]

          node = nodes[id]
          next unless node
          # links references only buy the connector record they name;
          # following them further pulled every relation's endpoints
          # into a class's closure (half the model per class)
          next if via_links && node.section != :connectors

          keep[id] = true
          node.refs.each { |r| frontier << [r, false] }
          node.links_refs.each { |r| frontier << [r, true] }
          # keeping a model element keeps its package ancestry; a kept
          # primitive keeps its EA_PrimitiveTypes_Package wrappers, so
          # the writer's parent-key chain does not cut it off
          next unless %i[model primitivetypes].include?(node.section)

          anc = nodes[node.parent_id]
          while anc && !keep[anc.id]
            keep[anc.id] = true
            anc.refs.each { |r| frontier << [r, false] } unless anc.section == :model
            anc = nodes[anc.parent_id]
          end
        end
        keep_diagrams(nodes, keep)
        keep
      end

      # The klass tables embed each class's EA diagram; diagrams point
      # INTO the model (their shapes carry modelElement ids), a
      # direction the closure never walks, so diagrams whose shapes
      # reference kept elements are kept in a second pass.
      def keep_diagrams(nodes, keep)
        nodes.each_value do |n|
          next unless n.section == :diagrams && n.tag == "diagram" ||
                      (n.section == :model && n.xmi_type == "umldi:Diagram")

          keep[n.id] = true if n.refs.any? { |r| keep[r] } ||
                               n.links_refs.any? { |r| keep[r] }
        end
      end

      def seed_ids(nodes, wanted)
        seeds = []
        wanted.each do |package, name|
          named = nodes.values.select { |n| n.name == name }
          next if named.empty?

          # package-anchored matches first; consumers resolve by name,
          # so when no package chain matches, every same-named element
          # is seeded and the resolver picks among them as usual
          anchored = package ? named.select { |n| under_package?(n, package, nodes) } : []
          (anchored.empty? ? named : anchored).each { |n| seeds << n.id }
        end
        seeds.uniq
      end

      def under_package?(node, package, nodes)
        anc = nodes[node.parent_id]
        while anc && anc.id != node.id
          return true if anc.name == package && anc.xmi_type == "uml:Package"

          anc = nodes[anc.parent_id]
        end
        false
      end

      # --- pass two: re-serialize the kept subtrees, per group ----------

      class GroupWriter < ::Moxml::SAX::Handler
        def initialize(keeps, outputs)
          @keeps = keeps
          @outputs = outputs
          @open = [] # [name, keys] - keys = group indexes keeping this element
          @section = []
          @events = 0
        end

        def on_start_document
          @outputs.each { |io| io << XML_DECL }
        end

        def on_start_element(name, attributes = {}, namespaces = {})
          Slicer.gc_when_bloated if (@events += 1) % 50_000 == 0
          section = section_for(name, @section.last)
          @section << section
          parent_keys = @open.empty? ? (0...@keeps.size).to_a : @open.last[1]
          keys =
            if section == :drop
              []
            elsif GATED[section]&.include?(name)
              id = attributes["xmi:id"] || attributes["xmi:idref"]
              if id
                parent_keys.select { |i| @keeps[i][id] }
              else
                parent_keys.dup
              end
            else
              parent_keys
            end
          @open << [name, keys]
          return if keys.empty?

          tag = +"<#{name}"
          namespaces.each { |p, u| tag << %( xmlns:#{p}="#{esc_attr(u)}") }
          attributes.each { |k, v| tag << %( #{k}="#{esc_attr(v)}") }
          tag << ">"
          keys.each { |i| @outputs[i] << tag }
        end

        def on_end_element(name)
          frame = @open.pop
          @section.pop
          frame[1].each { |i| @outputs[i] << "</#{name}>" } unless frame[1].empty?
        end

        def on_characters(text)
          return if @open.empty? || @open.last[1].empty?

          escaped = esc_text(text)
          @open.last[1].each { |i| @outputs[i] << escaped }
        end

        def on_cdata(text)
          return if @open.empty? || @open.last[1].empty?

          chunk = "<![CDATA[#{text}]]>"
          @open.last[1].each { |i| @outputs[i] << chunk }
        end

        private

        def section_for(name, current)
          return :model if name == "uml:Model"
          return :extension if name == "xmi:Extension"

          if current == :extension
            SECTION_CHILD[name] || :drop
          elsif current == :drop
            :drop
          else
            current
          end
        end

        # XML attribute-value normalization folds raw newlines and tabs
        # into spaces, which would flatten the asciidoc block structure
        # EA stores inside documentation attributes; character
        # references survive normalization, so emit those instead
        def esc_attr(value)
          value.gsub(/[&<>"\n\r\t]/) do |c|
            { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", '"' => "&quot;",
              "\n" => "&#xA;", "\r" => "&#xD;", "\t" => "&#x9;" }[c]
          end
        end

        def esc_text(value)
          value.gsub(/[&<>]/) do |c|
            { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;" }[c]
          end
        end
      end
    end
  end
end
