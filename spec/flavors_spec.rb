# frozen_string_literal: true

require "spec_helper"

# The Metanorma flavor profile library (kaleidl/kaleidl-testsuite#133),
# embedded from the testsuite's data/flavors.json.
RSpec.describe Kaleidl::Flavors do
  let(:catalogue) do
    JSON.parse(File.read(File.expand_path("../lib/kaleidl/flavors.json", __dir__)))
  end

  let(:ids) do
    %w[bipm bsh bsi cc cie csa dsa elf enosema evs gb generic iala
       iala-guideline iala-standard icc iec ieee ietf iho iso itu jcgm jis
       m3aawg mbxif nist ogc oiml oiml-cs pdfa plateau ribose swf un wmo]
  end

  it "carries the kaleidl-flavors/1 catalogue with the 36 flavors in id order" do
    expect(catalogue["schema"]).to eq("kaleidl-flavors/1")
    expect(described_class.ids).to eq(ids)
    expect(described_class.all.size).to eq(36)
    expect(described_class.ids).to eq(catalogue["flavors"].map { |entry| entry["id"] })
  end

  it "embeds each flavor's title, description, LML and YAML verbatim" do
    catalogue["flavors"].each do |entry|
      flavor = described_class.find(entry["id"])
      expect(flavor.title).to eq(entry["title"])
      expect(flavor.description).to eq(entry["description"])
      expect(flavor.lml).to eq(entry["lml"])
      expect(flavor.yaml).to eq(entry["yaml"])
    end
  end

  it "returns frozen flavors, the same record from find, and its member hash from to_h" do
    expect(described_class.all).to be_frozen
    described_class.all.each do |flavor|
      expect(flavor).to be_frozen
      expect(flavor.lml).to be_frozen
      expect(flavor.yaml).to be_frozen
      expect(described_class.find(flavor.id)).to equal(flavor)
      expect(flavor.to_h).to eq(
        id: flavor.id, title: flavor.title, description: flavor.description,
        lml: flavor.lml, yaml: flavor.yaml
      )
    end
    expect(described_class.find("no-such-flavor")).to be_nil
  end

  it "loads every flavor's LML and YAML realization to the same profile instances" do
    described_class.all.each do |flavor|
      lml_profile = Kaleidl.load_lml(flavor.lml)
      yaml_profile = Kaleidl.load_yaml(flavor.yaml)
      expect(lml_profile.style).not_to be_nil
      expect(yaml_profile.style).not_to be_nil
      expect(yaml_profile.instances.map(&:name)).to eq(lml_profile.instances.map(&:name))
    end
  end
end
