# frozen_string_literal: true

require "spec_helper"

RSpec.describe Kaleidl::Profile do
  let(:iso_lml) { File.join(VECTORS, "profiles", "iso_iec_label_style.lml") }
  let(:iso_yaml) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml") }
  let(:profile) { Kaleidl.load_profile(iso_lml) }

  it "wraps the loaded instances in typed Instance records" do
    expect(profile).to be_a(described_class)
    expect(profile.instances).not_to be_empty
    profile.instances.each do |instance|
      expect(instance).to be_a(Kaleidl::Instance)
      expect(instance.name).to be_a(String)
      expect(instance.type).to be_a(String)
      expect(instance.properties).to be_a(Hash)
    end
  end

  it "exposes the style, the typed lookups and the name listings" do
    expect(profile.style.name).to eq("ISOIECLabelStyle")
    expect(profile.style.type).to eq("LabelStyle")
    expect(profile.labeller("ClauseLabeller").type).to eq("Labeller")
    expect(profile.labeller_by_id("clause_labeller").name).to eq("ClauseLabeller")
    expect(profile.context("DocumentContext").type).to eq("LabelContext")
    expect(profile.template("ClauseLabelTemplate").type).to eq("LabelTemplate")
    expect(profile.labeller_names.size).to eq(31)
    expect(profile.context_names.size).to eq(11)
    expect(profile.template_names.size).to eq(49)
    expect(profile.sequence_names).to be_empty
  end

  it "returns nil for an unknown name or a wrong-typed instance" do
    expect(profile.instance("NoSuchInstance")).to be_nil
    expect(profile.labeller("ClauseLabeller")).not_to be_nil
    expect(profile.labeller("DocumentContext")).to be_nil
    expect(profile.context("ClauseLabeller")).to be_nil
  end

  it "unwraps references through Instance#ref and #refs" do
    labeller = profile.labeller("ClauseLabeller")

    expect(labeller.ref("sequence")).to eq("DecimalNumericSequence")
    expect(labeller.ref("context")).to eq("DocumentContext")
    expect(labeller.ref("id")).to eq("clause_labeller")
    expect(labeller.refs("template")).to eq(["ClauseLabelTemplate"])
    expect(labeller.refs("global_template")).to eq(["ClauseGlobalLabelTemplate"])
    expect(labeller.refs("missing")).to eq([])
  end

  it "compares equal by instance data and round-trips through Profile.new" do
    expect(Kaleidl.load_profile(iso_yaml)).to eq(profile)
    expect(described_class.new(profile.instances)).to eq(profile)
  end

  it "is a frozen, Ractor-shareable value from every loader" do
    skip "Ractor is not available on this Ruby" unless defined?(Ractor)
    loaded = [Kaleidl.load_profile(iso_lml), Kaleidl.load_profile(iso_yaml),
              Kaleidl.load_lml(File.read(iso_lml)),
              Kaleidl.load_yaml(File.read(iso_yaml))]

    loaded.each do |candidate|
      expect(candidate).to be_frozen
      expect(candidate.instances).to be_frozen
      expect(candidate.to_lml).to be_frozen
      expect(candidate.instances).to all(satisfy { |instance| Ractor.shareable?(instance) })
      expect(Ractor.shareable?(candidate)).to be(true)
      expect { candidate.instances << candidate.style }.to raise_error(FrozenError)
      expect { candidate.style.properties["id"] = "changed" }.to raise_error(FrozenError)
    end
  end

  it "copies and freezes the caller's data without touching the input" do
    properties = { "format" => "decimal" }
    instance = Kaleidl::Instance.new(name: "X", type: "NumericSequence",
                                     properties: properties)
    properties["format"] = "roman_upper"
    instances = [instance]
    candidate = described_class.new(instances)

    expect(instance.properties).to eq("format" => "decimal")
    expect(instance.properties).to be_frozen
    expect(instance).to be_frozen
    expect(instance.name).to be_frozen
    expect(properties).not_to be_frozen
    expect(candidate.instances).to be_frozen
    expect(instances).not_to be_frozen
    expect(candidate.instances.first).to equal(instance)
  end

  it "returns typed objects directly from the native tier" do
    native_profile = Kaleidl::Native.load_profile(iso_lml)
    expect(native_profile).to be_a(described_class)
    expect(native_profile.instances).to all(be_a(Kaleidl::Instance))

    engine = Kaleidl::Engine.new(native_profile)
    tree = Kaleidl::ContentElement.new(
      id: "doc", type: "document", context: "DocumentContext",
      children: [
        Kaleidl::ContentElement.new(id: "c1", type: "clause",
                                    context: "ClauseContext")
      ]
    )
    labels = Kaleidl::Native::Engine.label(native_profile, tree, {})
    expect(labels).not_to be_empty
    expect(labels.values).to all(be_a(Kaleidl::Label))
    expect(labels["c1"].value).to eq("1")
    expect(engine.label(tree).labels_by_element_id["c1"]).to eq(labels["c1"])
  end

  it "drives the Engine directly (the loaders return a Profile)" do
    engine = Kaleidl::Engine.new(profile)
    tree = Kaleidl::ContentElement.new(
      id: "doc", type: "document", context: "DocumentContext",
      children: [
        Kaleidl::ContentElement.new(id: "c1", type: "clause",
                                    context: "ClauseContext")
      ]
    )
    expect(engine.label(tree).labels_by_element_id["c1"].value).to eq("1")
  end
end
