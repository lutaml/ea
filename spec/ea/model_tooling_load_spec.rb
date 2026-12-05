# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"

# The lint and the diff must load on their own: a standalone install has
# no source adapter or lutaml-uml loaded beforehand to bring lutaml/model
# in for them.
RSpec.describe "model lint and diff loading" do
  it "loads both from a fresh process with only ea required" do
    script = 'require "ea"; Ea::ModelLint::Engine; Ea::ModelDiff::Comparator; ' \
             'Ea::ModelLint::Finding.new(rule: "r"); Ea::ModelDiff::Change.new(kind: "added"); puts "ok"'
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", "lib", "-e", script)

    expect(status.success?).to be(true), stderr
    expect(stdout).to include("ok")
  end
end
