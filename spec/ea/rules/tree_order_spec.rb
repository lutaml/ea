# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ea::Rules::TreeOrder do
  def element(name, tpos)
    Ea::Qea::Models::EaObject.new(
      ea_object_id: 1, name: name, object_type: "Class", tpos: tpos
    )
  end

  describe ".key" do
    it "orders positioned elements by their tree position" do
      positioned = element("zebra", 3)
      earlier = element("alpha", 1)

      expect([positioned, earlier].sort_by { |e| described_class.key(e) })
        .to eq [earlier, positioned]
    end

    it "puts the unpositioned elements first, alphabetically" do
      positioned = element("alpha", 1)
      unpositioned_b = element("Beta", nil)
      unpositioned_a = element("alpha", 0)

      expect([positioned, unpositioned_b, unpositioned_a]
        .sort_by { |e| described_class.key(e) })
        .to eq [unpositioned_a, unpositioned_b, positioned]
    end

    it "breaks a shared position by name, ignoring case" do
      colour = element("colour", 0)
      scene = element("Scene", 0)

      expect([scene, colour].sort_by { |e| described_class.key(e) })
        .to eq [colour, scene]
    end
  end

  describe ".resolve" do
    it "offers the same-named element that comes first in tree order" do
      later = element("GM_Point", 1)
      earlier = element("GM_Point", 0)

      expect(described_class.resolve([later, earlier])).to equal(earlier)
    end

    it "answers nil without candidates" do
      expect(described_class.resolve([])).to be_nil
    end
  end
end
