# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Kaleidl loaders" do
  let(:iso_yaml) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml") }
  let(:iso_lml) { File.join(VECTORS, "profiles", "iso_iec_label_style.lml") }

  describe ".load_profile" do
    it "loads a YAML profile path into the instance Hash" do
      profile = Kaleidl.load_profile(iso_yaml)
      instances = profile["instances"]

      expect(instances).to be_an(Array)
      expect(instances).not_to be_empty
      instances.each do |entry|
        expect(entry.keys).to include("name", "type", "properties")
        expect(entry["type"]).to be_a(String)
      end
    end

    it "loads a .lml profile path into the same instance data" do
      expect(Kaleidl.load_profile(iso_lml)).to eq(Kaleidl.load_profile(iso_yaml))
    end
  end

  describe ".load_yaml" do
    it "parses a YAML source string identically to the file loader" do
      expect(Kaleidl.load_yaml(File.read(iso_yaml)))
        .to eq(Kaleidl.load_profile(iso_yaml))
    end

    it "raises RuntimeError on malformed sources" do
      expect { Kaleidl.load_yaml(":: not a profile ::") }
        .to raise_error(RuntimeError, /\Akaleidl:/)
    end
  end

  describe ".load_lml" do
    it "parses an LML source string identically to the file loader" do
      expect(Kaleidl.load_lml(File.read(iso_lml)))
        .to eq(Kaleidl.load_profile(iso_lml))
    end
  end

  describe ".load_profile on a missing path" do
    it "raises RuntimeError" do
      expect { Kaleidl.load_profile(File.join(VECTORS, "profiles", "nope.yaml")) }
        .to raise_error(RuntimeError, /\Akaleidl:/)
    end
  end
end
