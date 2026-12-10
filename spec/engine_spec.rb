# frozen_string_literal: true

require "spec_helper"

RSpec.describe Kaleidl::Engine do
  let(:profile) { Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml")) }
  let(:golden_doc) { JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json"))) }

  def collect_ids(node)
    ids = [node["id"]]
    ids += node.fetch("children", []).flat_map { |child| collect_ids(child) }
    ids
  end

  describe "#label" do
    it "returns self and labels every tree element except the root" do
      engine = Kaleidl::Engine.new(profile)
      result = engine.label(golden_doc["root"])

      expect(result).to be(engine)
      # The root carries no labeller; every element under it is labeled
      # (the expected maps key on the non-root element ids).
      expect(result.labels_by_element_id.keys)
        .to contain_exactly(*(collect_ids(golden_doc["root"]) - [golden_doc["root"]["id"]]))
    end

    it "resolves the Label fields over the golden tree" do
      labels = Kaleidl::Engine.new(profile).label(golden_doc["root"]).labels_by_element_id

      expect(labels).not_to be_empty
      labels.each_value do |label|
        expect(label).to be_a(Kaleidl::Label)
        expect(label.value).to be_a(String)
        expect(label.reference).to be_a(String)
        expect(label.hierarchical).to(be(nil).or(be_a(String)))
        expect(label.sequence_value).to(be(nil).or(be_a(String)))
        expect(label.position).to(be(nil).or(be_an(Integer)))
        expect(label.labeller_id).to(be(nil).or(be_a(String)))
      end
      # The golden tree runs sequences: positions and raw sequence
      # values are resolved for the sequenced elements.
      expect(labels.values.select(&:position)).not_to be_empty
      expect(labels.values.select(&:sequence_value)).not_to be_empty
    end

    it "re-runs cleanly (a second label resets the run)" do
      engine = Kaleidl::Engine.new(profile)
      first = engine.label(golden_doc["root"]).labels_by_element_id
      second = engine.label(golden_doc["root"]).labels_by_element_id

      expect(second).to eq(first)
    end

    it "applies the element-id → label-text table (the -fr run)" do
      fr_profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", "mn112a-label-style.yaml"))
      doc = JSON.parse(File.read(File.join(VECTORS, "documents", "mn112a-tree.json")))
      table = JSON.parse(File.read(File.join(VECTORS, "documents", "labels-fr.json")))

      got = Kaleidl::Engine.new(fr_profile, table).label(doc["root"])
                           .labels_by_element_id
      want = JSON.parse(
        File.read(File.join(VECTORS, "expected", "mn112a-tree-labels-fr.json"))
      )

      expect(got.to_h { |id, l| [id, l.value] }).to eq(want.transform_values { |v| v["assignment"] })
    end

    it "uses an element's explicit number without taking a counter position" do
      clause = ->(id, extra = {}) { { "id" => id, "type" => "clause", "context" => "ClauseContext" }.merge(extra) }
      tree = { "id" => "doc", "type" => "document", "context" => "DocumentContext",
               "children" => [clause.("c3"), clause.("c3bis", "number" => "3bis"), clause.("c4")] }

      labels = Kaleidl::Engine.new(profile).label(tree).labels_by_element_id

      expect(%w[c3 c3bis c4].map { |id| labels[id].sequence_value }).to eq(%w[1 3bis 2])
    end
  end

  describe "#labels" do
    it "aliases labels_by_element_id" do
      engine = Kaleidl::Engine.new(profile)
      engine.label(golden_doc["root"])

      expect(engine.labels).to equal(engine.labels_by_element_id)
    end

    it "starts empty before any run" do
      expect(Kaleidl::Engine.new(profile).labels_by_element_id).to eq({})
    end
  end
end
