# frozen_string_literal: true

module Ea
  module Qea
    # Database container for all loaded EA models
    #
    # This class provides a unified container for all EA table collections
    # loaded from a QEA database. It stores collections by name and provides
    # accessor methods, statistics, and lookup functionality.
    #
    # @example Load and access database
    #   database = Ea::Qea::Services::DatabaseLoader.new("file.qea").load
    #   puts database.stats
    #   # => {"objects" => 693, "attributes" => 1910, ...}
    #
    #   classes = database.objects.find_by_type("Class")
    #   obj = database.find_object(123)
    class Database
      # @return [String] Path to the QEA file
      attr_reader :qea_path

      def initialize(qea_path, connection = nil)
        @qea_path = qea_path
        @connection = connection
        @collections = {}
        @deferred = {}
        @mutex = Mutex.new
      end

      # Collections of records by name. Resolves every deferred table
      # first: direct-hash readers (lint rules, the SVG emitter) must
      # observe the complete data, same as before lazy tables existed.
      #
      # @return [Hash<Symbol, Array>] loaded collections
      def collections
        resolve_all!
        @collections
      end

      # Set database connection
      #
      # @param connection [SQLite3::Database] Database connection
      # @return [void]
      attr_writer :connection

      # The DatabaseConnection the loader used. Kept (not connected)
      # so blob fetches can reopen the QEA file on demand; nil for
      # hand-constructed Databases.
      attr_accessor :blob_connection

      # Fetch a blob column value on demand by reopening the QEA file
      # read-only for the duration of the fetch. The container's load
      # connection is closed after load (an open handle locks the file
      # on Windows), so each fetch opens, reads, and closes per call —
      # fetched values are returned, never stored, keeping the frozen
      # container contract intact.
      #
      # @param table_name [String] EA table carrying the blob
      # @param pk_column [String] primary-key column of that table
      # @param column [String] the blob column to read
      # @param id [Object] primary-key value of the row
      # @return [String, nil] the blob value, or nil when no connection
      #   route exists, the row is absent, or the fetch fails
      def blob_value(table_name, pk_column, column, id)
        conn = blob_connection
        return nil unless conn

        conn.with_connection do |db|
          row = db.get_first_row(
            "SELECT #{quote_ident(column)} FROM #{quote_ident(table_name)} " \
            "WHERE #{quote_ident(pk_column)} = ?", [id]
          )
          row && row[column]
        end
      rescue StandardError
        # Best-effort accessor: missing/locked file, absent row or table
        # all mean "blob unavailable"; callers already handle nil.
        nil
      end

      # Fetch a t_image blob by its ImageID.
      #
      # @param image_id [Integer] t_image.ImageID
      # @return [String, nil] the Image blob, or nil when unavailable
      def image_blob(image_id)
        blob_value("t_image", "ImageID", "Image", image_id)
      end

      # Close the database connection if open
      # @return [void]
      def close_connection
        return unless @connection && !@connection.closed?

        @connection.close
      end

      # Add a collection to the database
      #
      # @param name [Symbol, String] Collection name (e.g., :objects)
      # @param records [Array] Array of model instances
      # @return [void]
      def add_collection(name, records)
        @mutex.synchronize do
          @collections[name.to_sym] = records.freeze
        end
      end

      # Register a lazy table load: the block resolves the collection
      # on first access. Keeps row models out of memory for tables a
      # consumer never touches (e.g. the diagram trio on the render
      # path), and defers the model-instantiation cost (the dominant
      # share of load time) until the data is actually read.
      #
      # @param name [Symbol] collection name
      # @param loader [Proc] resolves to the record Array when called
      # @return [void]
      def defer_collection(name, &loader)
        @mutex.synchronize do
          @deferred[name.to_sym] = loader
        end
      end

      # Collections resolved so far — the observability counterpart of
      # {#collection_names} for deferred loading.
      #
      # @return [Array<Symbol>] sorted names of loaded collections
      def loaded_collection_names
        @mutex.synchronize { @collections.keys.sort }
      end

      COLLECTION_ACCESSORS = %i[
        attributes operations operation_params connectors packages
        diagrams diagram_objects diagram_links object_constraints
        tagged_values object_properties attribute_tags xrefs
        stereotypes datatypes constraint_types connector_types
        diagram_types object_types status_types complexity_types
        documents scripts
      ].freeze

      # Maps EA SQL table names to collection accessor symbols.
      # Centralised here (MECE) so validators and services don't
      # each maintain their own case/when dispatch. Adding a new
      # table = adding one hash entry.
      TABLE_TO_COLLECTION = {
        "t_package" => :packages,
        "t_object" => :objects,
        "t_attribute" => :attributes,
        "t_operation" => :operations,
        "t_operationparams" => :operation_params,
        "t_connector" => :connectors,
        "t_diagram" => :diagrams,
        "t_diagramobjects" => :diagram_objects,
        "t_diagramlinks" => :diagram_links,
        "t_objectconstraint" => :object_constraints,
        "t_objectproperties" => :object_properties,
        "t_taggedvalue" => :tagged_values,
        "t_attributetag" => :attribute_tags,
        "t_xref" => :xrefs,
        "t_stereotypes" => :stereotypes,
        "t_datatypes" => :datatypes,
        "t_constrainttypes" => :constraint_types,
        "t_connectortypes" => :connector_types,
        "t_diagramtypes" => :diagram_types,
        "t_objecttypes" => :object_types,
        "t_statustypes" => :status_types,
        "t_complexitytypes" => :complexity_types,
        "t_documents" => :documents,
        "t_scripts" => :scripts
      }.freeze

      # @param table_name [String] EA SQL table name (e.g., "t_object")
      # @return [Array] the collection for that table, or [] if unknown
      def collection_for_table(table_name)
        name = TABLE_TO_COLLECTION[table_name]
        return [] unless name

        records = fetch(name)

        # t_object is wrapped in ObjectRepository — call .all to
        # get the plain Array that validators expect.
        records.is_a?(Repositories::ObjectRepository) ? records.all : records
      end

      COLLECTION_ACCESSORS.each do |name|
        define_method(name) do
          fetch(name)
        end
      end

      # Get objects collection (special: wrapped in ObjectRepository)
      #
      # @return [Repositories::ObjectRepository] Repository for objects
      def objects
        return @objects if defined?(@objects)

        @objects = Repositories::ObjectRepository.new(fetch(:objects))
      end

      # Get statistics for all collections
      #
      # @return [Hash<String, Integer>] Record counts by collection name
      #
      # @example
      #   database.stats
      #   # => {
      #   #   "objects" => 693,
      #   #   "attributes" => 1910,
      #   #   "connectors" => 908,
      #   #   ...
      #   # }
      def stats
        resolve_all!
        @collections.each_with_object({}) do |(name, records), hash|
          hash[name.to_s] = records.size
        end
      end

      # Get total number of records across all collections
      #
      # @return [Integer] Total record count
      def total_records
        resolve_all!
        @collections.values.sum(&:size)
      end

      def find_package(id)
        ensure_lookup_indexes
        @packages_by_id[id]
      end

      def find_attribute(id)
        ensure_lookup_indexes
        @attributes_by_id[id]
      end

      def find_connector(id)
        ensure_lookup_indexes
        @connectors_by_id[id]
      end

      def find_diagram(id)
        ensure_lookup_indexes
        @diagrams_by_id[id]
      end

      def attributes_for_object(id)
        ensure_lookup_indexes
        @attributes_by_object_id[id] || []
      end

      def operations_for_object(id)
        ensure_lookup_indexes
        @operations_by_object_id[id] || []
      end

      def operation_params_for(id)
        ensure_lookup_indexes
        @operation_params_by_id[id] || []
      end

      def child_packages_for(id)
        ensure_lookup_indexes
        @packages_by_parent[id] || []
      end

      def objects_in_package(id)
        ensure_lookup_indexes
        @objects_by_package_id[id] || []
      end

      def diagrams_in_package(id)
        ensure_lookup_indexes
        @diagrams_by_package_id[id] || []
      end

      def diagram_objects_for(id)
        ensure_lookup_indexes
        @diagram_objects_by_id[id] || []
      end

      def diagram_links_for(id)
        ensure_lookup_indexes
        @diagram_links_by_id[id] || []
      end

      # Find an object by ID. Uses the repository's primary-key index
      # rather than a scan: the parentid walk in QeaToXmi's
      # `cyclic_ancestry?` calls this once per ancestor hop per object.
      #
      # Hash lookup matches on eql?, so it would miss a Float id that a
      # scan's == would have caught. No caller here can do that:
      # t_object.Object_ID is declared Type::Integer and the model
      # coerces on construction, and every caller passes either such an
      # attribute or an explicit to_i. Deliberately left unguarded — a
      # scan fallback on miss would put every absent-parent lookup in
      # the ancestry walk back on a linear scan.
      def find_object(id)
        objects.find(id)
      end

      # Find object by ea_guid
      def find_object_by_guid(ea_guid)
        ensure_lookup_indexes
        @objects_by_guid[ea_guid]
      end

      # Get connectors involving a specific object (start or end)
      def connectors_for_object(object_id)
        ensure_lookup_indexes
        @connectors_by_object[object_id] || []
      end

      def constraints_for_object(object_id)
        ensure_lookup_indexes
        @constraints_by_object_id[object_id] || []
      end

      def tagged_values_for_element(ea_guid)
        ensure_lookup_indexes
        @tagged_values_by_element_id[ea_guid] || []
      end

      def properties_for_object(object_id)
        ensure_lookup_indexes
        @properties_by_object_id[object_id] || []
      end

      def xrefs_for_client(ea_guid)
        ensure_lookup_indexes
        @xrefs_by_client[ea_guid] || []
      end

      def attribute_tags_for_element(element_id)
        ensure_lookup_indexes
        @attribute_tags_by_element_id[element_id] || []
      end

      # Check if database is empty
      #
      # @return [Boolean] true if no collections loaded
      def empty?
        total_records.zero?
      end

      # Get collection names
      #
      # @return [Array<Symbol>] Array of collection names, including
      # tables registered but not yet loaded
      def collection_names
        (@collections.keys + @deferred.keys).sort
      end

      # Freeze loaded collections (records immutable) without forcing
      # deferred tables and without freezing the container itself —
      # internal lazy state (table resolution, lookup-index memoization)
      # keeps working after seal. The loader seals instead of freezing
      # so a sealed container can still answer accesses for tables it
      # has not touched yet.
      #
      # @return [self]
      def seal
        @collections.each_value(&:freeze)
        self
      end

      # Freeze everything: resolve all deferred tables, build all
      # lookup indexes, freeze the collections and the container.
      # Consumers wanting a hard-frozen database call this explicitly;
      # the loader uses #seal to keep lazy resolution available.
      #
      # @return [self]
      def freeze
        objects
        ensure_lookup_indexes
        @collections.freeze
        super
      end

      private

      # Resolve one collection, loading a deferred table on first
      # access. Resolution is single-shot and deterministic; the
      # mutex keeps concurrent first accesses from double-loading.
      #
      # @param name [Symbol] collection name
      # @return [Array, Repositories::ObjectRepository] the records
      def fetch(name)
        @mutex.synchronize do
          loader = @deferred.delete(name)
          @collections[name] = loader.call.freeze if loader
          @collections[name] || []
        end
      end

      # Resolve every deferred table. Used by whole-database readers
      # (stats, total_records, collections) whose answers are defined
      # over the complete data.
      #
      # @return [void]
      def resolve_all!
        names = @mutex.synchronize { @deferred.keys.dup }
        names.each { |name| fetch(name) }
      end

      # @param name [String] SQL identifier from the EA schema
      # @return [String] double-quoted, escaped identifier
      def quote_ident(name)
        %("#{name.to_s.gsub('"', '""')}")
      end

      def ensure_lookup_indexes
        return if @lookup_indexes_built

        build_lookup_indexes
        @lookup_indexes_built = true
      end

      def build_group_index(collection, method, single: false)
        collection.each_with_object({}) do |item, hash|
          key = item.public_send(method)
          next unless key

          single ? (hash[key] = item) : ((hash[key] ||= []) << item)
        end
      end

      def build_lookup_indexes
        build_primary_indexes
        build_secondary_indexes
      end

      def build_primary_indexes
        build_object_indexes
        build_feature_indexes
        build_connector_indexes
        build_diagram_indexes
      end

      def build_object_indexes
        @objects_by_guid = build_group_index(objects, :ea_guid, single: true)
        @objects_by_package_id = build_group_index(objects, :package_id)
        @packages_by_parent = build_group_index(packages, :parent_id)
      end

      def build_feature_indexes
        @attributes_by_object_id = build_group_index(attributes, :ea_object_id)
        @operations_by_object_id = build_group_index(operations, :ea_object_id)
        @operation_params_by_id = build_group_index(operation_params,
                                                    :operationid)
      end

      def build_connector_indexes
        @connectors_by_start = build_group_index(connectors, :start_object_id)
        @connectors_by_end = build_group_index(connectors, :end_object_id)
        @connectors_by_object = {}
        @connectors_by_start.each do |id, conns|
          (@connectors_by_object[id] ||= []).concat(conns)
        end
        @connectors_by_end.each do |id, conns|
          (@connectors_by_object[id] ||= []).concat(conns)
        end
        # A reflexive connector (start and end on the same object) is in
        # both indexes, so it reaches the merged list twice.
        @connectors_by_object.each_value(&:uniq!)
      end

      def build_diagram_indexes
        @diagrams_by_package_id = build_group_index(diagrams, :package_id)
        @diagram_objects_by_id = build_group_index(diagram_objects, :diagram_id)
        @diagram_links_by_id = build_group_index(diagram_links, :diagramid)
      end

      def build_secondary_indexes
        @packages_by_id = build_group_index(packages, :package_id, single: true)
        @connectors_by_id = build_group_index(connectors, :connector_id,
                                              single: true)
        @diagrams_by_id = build_group_index(diagrams, :diagram_id, single: true)
        @attributes_by_id = build_group_index(attributes, :id, single: true)
        @constraints_by_object_id = build_group_index(object_constraints,
                                                      :ea_object_id)
        @tagged_values_by_element_id = build_group_index(tagged_values,
                                                         :element_id)
        @properties_by_object_id = build_group_index(object_properties,
                                                     :ea_object_id)
        @xrefs_by_client = build_group_index(xrefs, :client)
        @attribute_tags_by_element_id = build_group_index(attribute_tags,
                                                          :element_id)
      end
    end
  end
end
