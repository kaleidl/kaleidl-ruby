# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Kaleidl loaders" do
  let(:iso_yaml) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml") }
  let(:iso_lml) { File.join(VECTORS, "profiles", "iso_iec_label_style.lml") }

  describe ".load_profile" do
    it "loads a YAML profile path into a typed Profile" do
      profile = Kaleidl.load_profile(iso_yaml)

      expect(profile).to be_a(Kaleidl::Profile)
      expect(profile.instances).not_to be_empty
      profile.instances.each do |instance|
        expect(instance).to be_a(Kaleidl::Instance)
        expect(instance.name).to be_a(String)
        expect(instance.type).to be_a(String)
        expect(instance.properties).to be_a(Hash)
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

    it "raises ParseError on malformed sources" do
      expect { Kaleidl.load_yaml(":: not a profile ::") }
        .to raise_error(Kaleidl::ParseError, /YAML profile parse failed/)
    end
  end

  describe ".load_lml" do
    it "parses an LML source string identically to the file loader" do
      expect(Kaleidl.load_lml(File.read(iso_lml)))
        .to eq(Kaleidl.load_profile(iso_lml))
    end
  end

  describe "MN 112 Validation rejections" do
    it "rejects a wrong schema and duplicate instance names" do
      expect { Kaleidl.load_yaml("schema: mn112/2\ninstances: []\n") }
        .to raise_error(Kaleidl::ParseError, /unsupported schema/)
      duplicate = "schema: mn112/1\ninstances:\n" \
                  "- name: A\n  type: LabelStyle\n  properties: {}\n" \
                  "- name: A\n  type: LabelContext\n  properties: {}\n"
      expect { Kaleidl.load_yaml(duplicate) }
        .to raise_error(Kaleidl::ParseError, /duplicate instance name/)
    end

    it "rejects unresolved references and YAML aliases" do
      unresolved = "schema: mn112/1\ninstances:\n- name: A\n" \
                   "  type: LabelStyle\n  properties: {labellers: [{ref: Nowhere}]}\n"
      expect { Kaleidl.load_yaml(unresolved) }
        .to raise_error(Kaleidl::ResolutionError, /references undefined instance/)
      alias_doc = "schema: mn112/1\ninstances:\n" \
                  "- name: A\n  type: LabelStyle\n  properties: &a {}\n" \
                  "- name: B\n  type: LabelContext\n  properties: *a\n"
      expect { Kaleidl.load_yaml(alias_doc) }
        .to raise_error(Kaleidl::ParseError, /aliases are not allowed/)
    end

    it "rejects LML duplicates and unresolved references" do
      duplicate = "instance S < LabelStyle { name = \"S\" }\n" \
                  "instance S < LabelStyle { name = \"T\" }\n"
      expect { Kaleidl.load_lml(duplicate) }
        .to raise_error(Kaleidl::ParseError, /duplicate instance name/)
      unresolved = "instance S < LabelStyle { name = \"S\" }\n" \
                   "instance L < Labeller { id = \"l\" context = Missing " \
                   "type = \"clause\" }\n"
      expect { Kaleidl.load_lml(unresolved) }
        .to raise_error(Kaleidl::ResolutionError, /references undefined instance/)
    end
  end

  describe ".load_profile on a missing path" do
    it "raises ParseError" do
      expect { Kaleidl.load_profile(File.join(VECTORS, "profiles", "nope.yaml")) }
        .to raise_error(Kaleidl::ParseError, /cannot read/)
    end
  end
end
