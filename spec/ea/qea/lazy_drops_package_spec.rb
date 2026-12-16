# frozen_string_literal: true

require "spec_helper"

# A package's stereotype is what lets the data dictionary head a module
# as «ApplicationSchema». EA keeps it in two places — the `Stereotypes`
# xref of the package's ea_guid, and the Stereotype column of the
# t_object row that mirrors the package — and the lazy package facade
# answered neither. PackageDrop reads `stereotype.first` and
# `definition`, so the facade answers an Array and the package's note.
RSpec.describe "QEA lazy package stereotype" do
  let(:database) { build_parity_database }
  let(:context) { Ea::Qea::LazyDrops.for(database) }
  let(:document) { Ea::Qea::LazyDrops::LazyDocument.new(context) }
  let(:root) { Ea::Xmi::LiquidDrops::RootDrop.new(document, nil, context.drop_options) }

  def all_packages(packages = root.packages)
    packages.flat_map { |package| [package] + all_packages(Array(package.packages)) }
  end

  def package_named(name)
    all_packages.find { |package| package.name == name }
  end

  def nested_package_named(name)
    document.packages.find { |p| p.name == "Model" }
            .packages.find { |p| p.name == "CityGML" }
            .packages.find { |p| p.name == name }
  end

  it "exposes the stereotype EA applies through the package's xref" do
    expect(package_named("CityObjectGroup").stereotype).to eq("ApplicationSchema")
  end

  it "exposes the stereotype kept on the package's own t_object row" do
    expect(package_named("Versioning").stereotype).to eq("ApplicationSchema")
  end

  it "answers nil for a package carrying no stereotype" do
    expect(package_named("Model").stereotype).to be_nil
  end

  it "serves the stereotype as the array the package model carries" do
    package = nested_package_named("CityObjectGroup")

    expect(package.stereotype).to eq(["ApplicationSchema"])
    expect(package.name).to eq("CityObjectGroup")
  end

  it "agrees with the whole-document package transformer on the stereotype" do
    ea_package = database.packages.find { |p| p.name == "CityObjectGroup" }
    whole = Ea::Qea::Factory::PackageTransformer.new(database).transform(ea_package)

    expect(whole.stereotype).to eq(["ApplicationSchema"])
    expect(package_named("CityObjectGroup").stereotype).to eq(whole.stereotype.first)
  end

  it "keeps the package note's entities as the XMI route reads them" do
    citygml = package_named("CityGML")

    expect(citygml.definition).to eq("Core &amp; thematic modules")
  end

  it "serves the package's xmi id alongside its name" do
    package = package_named("CityObjectGroup")

    expect(package.name).to eq("CityObjectGroup")
    expect(package.xmi_id).to eq(
      Ea::GuidFormat.ea_guid_to_xmi_id(parity_guid("P", 3), prefix: "EAPK"),
    )
  end

  # The package metadata table of the plugin's
  # _packages_data_dictionary.liquid.
  it "renders the package's stereotype and description" do
    template = <<~LIQUID
      {{equalsigns}} {{ package.name }}
      |===
      h|Description:    | {{ package.definition | html2adoc }}
      h|Stereotype:     | {% if package.stereotype %}«{{package.stereotype}}»{% else %}None{% endif %}
      |===
    LIQUID

    rendered = Liquid::Template.parse(template)
                               .render("package" => package_named("CityObjectGroup"),
                                       "equalsigns" => "==")

    expect(rendered).not_to include("Liquid error")
    expect(rendered).to include("CityObjectGroup")
    expect(rendered).to include("«ApplicationSchema»")
  end

  it "renders None for a package without a stereotype" do
    template = "{% if package.stereotype %}«{{package.stereotype}}»{% else %}None{% endif %}"

    expect(Liquid::Template.parse(template).render("package" => package_named("Model")))
      .to eq("None")
  end
end

# The datamodel-description pipeline's entity and diagram dictionaries
# walk every package below the one they stand at through
# `children_packages`; Lutaml::Uml::Package answers the subtree there,
# so the lazy package must too (direct children alone drop the nested
# packages from those dictionaries).
RSpec.describe "QEA lazy package descendants" do
  let(:database) { build_parity_database }
  let(:context) { Ea::Qea::LazyDrops.for(database) }
  let(:document) { Ea::Qea::LazyDrops::LazyDocument.new(context) }

  it "answers the whole subtree like Lutaml::Uml::Package" do
    model = document.packages.find { |p| p.name == "Model" }

    names = model.children_packages.map(&:name)

    expect(names).to include("CityGML", "CityObjectGroup")
  end

  it "does not list a package twice" do
    model = document.packages.find { |p| p.name == "Model" }

    expect(model.children_packages.map(&:name).uniq.length)
      .to eq(model.children_packages.map(&:name).length)
  end
end
