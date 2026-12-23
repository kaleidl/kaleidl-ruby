# frozen_string_literal: true

require "spec_helper"

# LML serialization: Profile#to_lml writes a loaded profile back to the
# canonical LML realization, and the output parses back to the same
# instance data — from either realization, for every vector profile.
# Mirrors kaleidl-ts test/lml-writer.test.ts.
RSpec.describe "Kaleidl::Profile#to_lml" do
  let(:profiles_dir) { File.join(VECTORS, "profiles") }
  let(:yaml_profiles) { Dir[File.join(profiles_dir, "*.yaml")].sort }

  def records(profile)
    profile.instances.to_h { |instance| [instance.name, instance.to_h] }
  end

  it "emits canonical headers, ref:(Name) references and inline blocks" do
    gb = Kaleidl.load_profile(File.join(profiles_dir, "gb_2020_label_style.yaml"))
    text = gb.to_lml
    expect(text).to start_with("instance GB2020LabelStyle < LabelStyle {")
    expect(text).to include("sequence = ref:(DecimalNumericSequence)")

    iso = Kaleidl.load_profile(File.join(profiles_dir, "iso_iec_label_style.yaml"))
    iso_text = iso.to_lml
    expect(iso_text)
      .to include('condition = { type = "element_count_gt" threshold = 1 }')
    expect(iso_text).to include(
      "template = [ref:(NoteSingleLabelTemplate), " \
      "ref:(NoteMultipleLabelTemplate)]",
    )
    expect(iso_text).to include("definition {\n")
  end

  it "round-trips every YAML vector profile and is deterministic" do
    yaml_profiles.each do |path|
      profile = Kaleidl.load_profile(path)
      lml = profile.to_lml
      reparsed = Kaleidl.load_lml(lml)
      expect(records(reparsed)).to eq(records(profile)), "#{path}: instance data"
      expect(reparsed.to_lml).to eq(lml), "#{path}: deterministic"
    end
  end

  it "round-trips every LML vector profile" do
    yaml_profiles.each do |path|
      lml_path = path.sub(/\.yaml\z/, ".lml")
      profile = Kaleidl.load_profile(lml_path)
      lml = profile.to_lml
      expect(records(Kaleidl.load_lml(lml))).to eq(records(profile)),
        "#{lml_path}: instance data"
    end
  end
end
