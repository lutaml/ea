# frozen_string_literal: true

module Ea
  module Qea
    module Services
      # DatabaseLoader orchestrates loading all EA tables into a Database
      #
      # This service loads all enabled tables from the QEA database,
      # converts database rows to model instances, and populates a
      # Database container with the results.
      #
      # @example Load a database
      #   loader = DatabaseLoader.new("model.qea")
      #   loader.on_progress do |table, current, total|
      #     puts "Loading #{table}: #{current}/#{total}"
      #   end
      #   database = loader.load
      #
      # @example Load a single table
      #   loader = DatabaseLoader.new("model.qea")
      #   objects = loader.load_table("t_object")
      class DatabaseLoader
        # @return [String] Path to QEA file
        attr_reader :qea_path

        # @return [Configuration] Configuration instance
        attr_reader :config

        # Table name to model class mapping
        MODEL_CLASSES = {
          "t_object" => Models::EaObject,
          "t_attribute" => Models::EaAttribute,
          "t_operation" => Models::EaOperation,
          "t_operationparams" => Models::EaOperationParam,
          "t_connector" => Models::EaConnector,
          "t_package" => Models::EaPackage,
          "t_diagram" => Models::EaDiagram,
          "t_diagramobjects" => Models::EaDiagramObject,
          "t_diagramlinks" => Models::EaDiagramLink,
          "t_objectconstraint" => Models::EaObjectConstraint,
          "t_taggedvalue" => Models::EaTaggedValue,
          "t_objectproperties" => Models::EaObjectProperty,
          "t_attributetag" => Models::EaAttributeTag,
          "t_xref" => Models::EaXref,
          "t_document" => Models::EaDocument,
          "t_image" => Models::EaImage,
          "t_glossary" => Models::EaGlossary,
          "t_lists" => Models::EaList,
          "t_versions" => Models::EaVersion,
          "t_phase" => Models::EaPhase,
          "t_authors" => Models::EaAuthor,
          "t_secrypt" => Models::EaSecrypt,
          "t_palette" => Models::EaPalette,
          "t_paletteitem" => Models::EaPaletteItem,
          "t_implement" => Models::EaImplement,
          "t_roleconstraint" => Models::EaRoleConstraint,
          "t_objectproblems" => Models::EaObjectProblem,
          "t_objectrisks" => Models::EaObjectRisk,
          "t_objecttests" => Models::EaObjectTest,
          "t_objecteffort" => Models::EaObjectEffort,
          "t_objectresource" => Models::EaObjectResource,
          "t_objectscenarios" => Models::EaObjectScenario,
          "t_objectrequires" => Models::EaObjectRequire,
          "t_objecttrx" => Models::EaObjectTrx,
          "t_script" => Models::EaScript,
          "t_stereotypes" => Models::EaStereotype,
          "t_datatypes" => Models::EaDatatype,
          "t_constrainttypes" => Models::EaConstraintType,
          "t_connectortypes" => Models::EaConnectorType,
          "t_diagramtypes" => Models::EaDiagramType,
          "t_objecttypes" => Models::EaObjectType,
          "t_statustypes" => Models::EaStatusType,
          "t_complexitytypes" => Models::EaComplexityType
        }.freeze

        # Initialize loader
        #
        # @param qea_path [String] Path to QEA file
        # @param config [Configuration, nil] Optional configuration
        def initialize(qea_path, config = nil)
          @qea_path = qea_path
          @config = config || Configuration.load
          @progress_callback = nil
          @connection = Infrastructure::DatabaseConnection.new(qea_path)
        end

        # Set progress callback
        #
        # @yield [table_name, current, total] Progress information
        # @yieldparam table_name [String] Current table being loaded
        # @yieldparam current [Integer] Records loaded so far
        # @yieldparam total [Integer] Total records in table
        # @return [self]
        def on_progress(&block)
          @progress_callback = block
          self
        end

        # Load entire database
        #
        # Tables register as deferred loads rather than materializing
        # up front: row-model instantiation dominates load cost, and
        # consumers that never touch a table (the diagram trio on the
        # klass-table path) no longer pay for it. First access loads
        # through a reopened connection — nothing keeps the file
        # handle open (a persistent handle locks the file on Windows).
        #
        # @return [Database] Populated database instance
        # @raise [Errno::ENOENT] if QEA file not found
        # @raise [SQLite3::Exception] if database access fails
        def load
          @connection.connect unless @connection.connected?
          db = @connection.connection

          database = Database.new(@qea_path, db)
          # Kept for on-demand blob fetches and deferred table loads
          # after load (the connection itself closes in ensure;
          # Database reopens per fetch/resolve).
          database.blob_connection = @connection

          @config.enabled_tables.each do |table_def|
            database.defer_collection(table_def.collection_name) do
              @connection.with_connection do |live|
                load_table_records(live, table_def)
              end
            end
          end

          database.seal
        ensure
          # All tables are in memory; nothing keeps the handle open, and
          # an open handle locks the file on Windows. Blob fetches go
          # through Database#blob_value, which reopens per call.
          @connection.close
        end

        # Load a single table
        #
        # @param table_name [String] Table name to load
        # @return [Array] Array of model instances
        # @raise [ArgumentError] if table not configured or not enabled
        def load_table(table_name)
          table_def = @config.table_config_for(table_name)
          unless table_def
            raise ArgumentError,
                  "Table #{table_name} not configured"
          end
          unless table_def.enabled
            raise ArgumentError,
                  "Table #{table_name} not enabled"
          end

          @connection.with_connection do |db|
            load_table_records(db, table_def)
          end
        end

        # Get quick statistics without full loading
        #
        # @return [Hash<String, Integer>] Table names to record counts
        def quick_stats
          stats = {}

          @connection.with_connection do |db|
            @config.enabled_tables.each do |table_def|
              reader = Infrastructure::TableReader.new(db, table_def.table_name)
              stats[table_def.collection_name] = reader.table_exists? ? reader.count : 0
            end
          end

          stats
        end

        private

        # Load records for a table
        #
        # @param db [SQLite3::Database] Database connection
        # @param table_def [Configuration::TableDefinition] Table config
        # @return [Array] Array of model instances
        def load_table_records(db, table_def)
          table_name = table_def.table_name
          model_class = MODEL_CLASSES[table_name]
          raise ArgumentError, "No model class for table #{table_name}" unless model_class

          reader = Infrastructure::TableReader.new(db, table_name)
          return [] unless reader.table_exists?

          columns = load_columns(reader, table_def)
          total = reader.count
          records = []
          index = 0

          reader.each_row(columns: columns) do |row|
            index += 1
            record = model_class.from_db_row(scrub_row(row))
            records << record if record
            if @progress_callback
              report_progress(table_name, index,
                              total)
            end
          rescue ArgumentError, TypeError, EncodingError => e
            warn "Error loading #{table_name} row #{index}: #{e.message}"
          rescue StandardError => e
            # Catch-all for record-level failures: skip bad records,
            # don't abort the entire load. Connection-level errors propagate.
            warn "Unexpected error loading #{table_name} row #{index}: " \
                 "#{e.message}"
          end

          records
        end

        # Column subset for the load. In blob-free mode the declared
        # blob columns are cut from the SELECT — the table's metadata
        # still loads and the blob resolves on demand via
        # Database#blob_value.
        #
        # @param reader [Infrastructure::TableReader]
        # @param table_def [Configuration::TableDefinition]
        # @return [Array<String>, nil] columns to select, nil for all
        def load_columns(reader, table_def)
          return nil if @config.include_blobs

          blobs = Array(table_def.blob_columns)
          return nil if blobs.empty?

          reader.column_names - blobs
        end

        # Replace invalid byte sequences (e.g. CP1252 bytes stored by
        # older EA projects) so one bad field no longer drops the whole
        # row at model-build time.
        #
        # @param row [Hash] database row with string keys
        # @return [Hash] row with UTF-8-clean string values
        def scrub_row(row)
          return row unless row.is_a?(Hash)

          row.transform_values do |value|
            value.is_a?(String) ? value.scrub : value
          end
        end

        # Report progress to callback
        #
        # @param table_name [String] Current table
        # @param current [Integer] Current record count
        # @param total [Integer] Total records
        def report_progress(table_name, current, total)
          @progress_callback.call(table_name, current, total)
        rescue StandardError => e
          # Progress callbacks are user-supplied; isolate their failures from
          # the load pipeline. The callback's contract is "best effort".
          warn "Error in progress callback: #{e.message}"
        end
      end
    end
  end
end
