# frozen_string_literal: true

module Ea
  module ModelLint
    # One thing worth a look in a model: what was found (rule), how much
    # it matters (severity), where (element and package), and why.
    class Finding < Lutaml::Model::Serializable
      SEVERITIES = %w[error warning].freeze

      attribute :rule, :string
      attribute :severity, :string
      attribute :element_id, :string
      attribute :element_name, :string
      attribute :package, :string
      attribute :message, :string

      json do
        map "rule", to: :rule
        map "severity", to: :severity
        map "elementId", to: :element_id
        map "elementName", to: :element_name
        map "package", to: :package
        map "message", to: :message
      end

      def error?
        severity == "error"
      end
    end
  end
end
