# frozen_string_literal: true

require "spec_helper"

# Ractor support: the extension registers itself Ractor-safe in its init
# (rb_ext_ractor_safe) before defining its methods, and holds no
# process-global mutable state — the loaders, Engine#label, sequence
# evaluation and the typed model classes all work inside non-main
# Ractors.
RSpec.describe "Ractor support" do
  let(:lml_source) { File.read(File.join(VECTORS, "profiles", "iso_iec_label_style.lml")).freeze }
  let(:yaml_source) { File.read(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml")).freeze }
  let(:profile_path) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml").freeze }
  let(:golden_path) { File.join(VECTORS, "documents", "golden-tree.json").freeze }
  let(:golden_root) { Ractor.make_shareable(JSON.parse(File.read(golden_path))["root"]) }

  def ractor_value(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  def label_pairs(labels)
    labels.transform_values { |label| [label.value, label.reference] }
  end

  def main_label_pairs
    label_pairs(
      Kaleidl::Engine.new(Kaleidl.load_lml(lml_source))
        .label(JSON.parse(File.read(golden_path))["root"])
        .labels_by_element_id
    )
  end

  before do
    skip "Ractor is not available on this Ruby" unless defined?(Ractor)
  end

  it "labels a tree identically inside a non-main Ractor" do
    ractor_labels = ractor_value(Ractor.new(lml_source, golden_root) do |source, root|
      labels = Kaleidl::Engine.new(Kaleidl.load_lml(source)).label(root).labels_by_element_id
      Ractor.make_shareable(labels.transform_values { |label| [label.value, label.reference] })
    end)

    expect(ractor_labels).to eq(main_label_pairs)
  end

  it "loads LML, YAML and profile files inside a non-main Ractor" do
    result = ractor_value(Ractor.new(lml_source, yaml_source, profile_path) do |lml, yaml, path|
      [Kaleidl.load_lml(lml).instances.size,
       Kaleidl.load_yaml(yaml).instances.size,
       Kaleidl.load_profile(path).instances.size]
    end)

    expect(result).to eq([Kaleidl.load_lml(lml_source).instances.size,
                          Kaleidl.load_yaml(yaml_source).instances.size,
                          Kaleidl.load_profile(profile_path).instances.size])
  end

  it "resolves sequences and the version inside a non-main Ractor" do
    result = ractor_value(Ractor.new do
      spec = Kaleidl.lookup_sequence("DecimalNumericSequence")
      [Kaleidl.version.dup.freeze,
       spec && spec["name"].dup.freeze,
       Kaleidl.sequence_value("DecimalNumericSequence", 3).dup.freeze]
    end)

    expect(result).to eq([Kaleidl.version, "DecimalNumericSequence", "3"])
  end

  it "labels a ContentElement tree built inside a non-main Ractor" do
    result = ractor_value(Ractor.new(lml_source) do |source|
      profile = Kaleidl.load_lml(source)
      doc = Kaleidl::ContentElement.new(id: "doc", type: "document", context: "DocumentContext")
      c1 = doc.add_child(Kaleidl::ContentElement.new(id: "c1", type: "clause", context: "ClauseContext"))
      c1.add_child(Kaleidl::ContentElement.new(id: "c1_1", type: "subclause"))
      labels = Kaleidl::Engine.new(profile).label(doc).labels_by_element_id
      Ractor.make_shareable(labels.transform_values { |label| [label.value, label.reference] })
    end)

    expect(result["c1"]).to eq(["1", "Clause 1"])
    expect(result["c1_1"][0]).to eq("1.1")
  end

  it "shares a profile across Ractors when it is made shareable" do
    shared = Ractor.make_shareable(Kaleidl.load_lml(lml_source))
    count = ractor_value(Ractor.new(shared, golden_root) do |profile, root|
      Kaleidl::Engine.new(profile).label(root).labels_by_element_id.size
    end)

    expected = Kaleidl::Engine.new(Kaleidl.load_lml(lml_source))
      .label(JSON.parse(File.read(golden_path))["root"]).labels_by_element_id.size
    expect(count).to eq(expected)
  end

  it "runs concurrent Ractors with identical results" do
    runs = Array.new(4) do
      Ractor.new(lml_source, golden_root) do |source, root|
        labels = Kaleidl::Engine.new(Kaleidl.load_lml(source)).label(root).labels_by_element_id
        Ractor.make_shareable(labels.transform_values { |label| [label.value, label.reference] })
      end
    end.map { |ractor| ractor_value(ractor) }

    expect(runs.uniq.size).to eq(1)
    expect(runs.first).to eq(main_label_pairs)
  end

  it "raises engine errors inside a Ractor without escaping the Ractor" do
    outcome = ractor_value(Ractor.new("nope".freeze) do |bad|
      begin
        Kaleidl.load_yaml(bad)
        :none
      rescue Kaleidl::ParseError => e
        e.message.include?("mapping") ? :mapping_error : :other_error
      end
    end)

    expect(outcome).to eq(:mapping_error)
  end
end
