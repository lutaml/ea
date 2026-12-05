# frozen_string_literal: true

module Ea
  module ModelDiff
    # The changes between two models; serialization is the framework's.
    class Report < Lutaml::Model::Serializable
      attribute :old_source, :string
      attribute :new_source, :string
      attribute :changes, Change, collection: true, initialize_empty: true

      json do
        map "oldSource", to: :old_source
        map "newSource", to: :new_source
        map "changes", to: :changes, render_empty: true
      end

      def identical?
        changes.empty?
      end

      def changes_for(kind)
        changes.select { |change| change.kind == kind.to_s }
      end
    end
  end
end
