# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Rules::AttributeOrder do
  def attribute(name, pos)
    Ea::Qea::Models::EaAttribute.new(
      id: 1, ea_object_id: 1, name: name, pos: pos,
      type: "String", lower_bound: "0", upper_bound: "1"
    )
  end

  describe ".key" do
    it "orders by position" do
      second = attribute("first", 2)
      first = attribute("second", 1)

      expect([second, first].sort_by { |a| described_class.key(a) })
        .to eq [first, second]
    end

    it "breaks a shared position by name" do
      length = attribute("length", 2)
      bridge_type = attribute("bridgeType", 2)

      expect([length, bridge_type].sort_by { |a| described_class.key(a) })
        .to eq [bridge_type, length]
    end
  end
end
