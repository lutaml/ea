# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Ea::Qea deferred table loading" do
  let(:qea_path) do
    File.expand_path("../../../examples/qea/basic.qea", __dir__)
  end

  def load_database
    Ea::Qea::Services::DatabaseLoader.new(qea_path).load
  end

  it "registers every enabled table without materializing any" do
    database = load_database

    expect(database.collection_names).to include(
      :objects, :packages, :connectors, :diagrams, :xrefs
    )
    expect(database.loaded_collection_names).to be_empty
  end

  it "materializes a table on first access" do
    database = load_database

    expect(database.diagrams).not_to be_empty
    expect(database.loaded_collection_names).to include(:diagrams)
    expect(database.collection_for_table("t_diagram")).to be_frozen
  end

  it "never materializes tables the consumer does not touch" do
    database = load_database
    expect(database.objects.all).not_to be_empty
    expect(database.packages).not_to be_empty

    expect(database.loaded_collection_names)
      .to contain_exactly(:objects, :packages)
    expect(database.collection_names).to include(:diagram_objects)
  end

  it "resolves every table for whole-database readers" do
    database = load_database
    counts = database.stats

    expect(counts.keys).to include("objects", "versions", "glossaries")
    expect(database.collections[:versions]).to eq([])
    expect(database.total_records).to be > 0
    expect(database.loaded_collection_names).to eq(database.collection_names)
  end

  it "answers indexes through lazily resolved collections" do
    database = load_database
    object = database.objects.all.first

    expect(database.find_object_by_guid(object.ea_guid)).not_to be_nil
    expect(database.child_packages_for(object.package_id)).to be_a(Array)
  end

  it "keeps the hand-built add_collection path working" do
    database = Ea::Qea::Database.new(qea_path)
    database.add_collection(:objects, [])

    expect(database.objects.all).to be_empty
    expect(database.collection_for_table("t_package")).to be_empty
  end

  it "stays sealed, not frozen, after load" do
    database = load_database

    expect(database).not_to be_frozen
    expect(database.freeze).to be_frozen
  end
end
