# frozen_string_literal: true

require "spec_helper"

# The label manifest (kaleidl/kaleidl-rs#85, kaleidl/kaleidl-ruby#163):
# Label#manifest, Result#manifest / #manifest_json and Engine#manifest /
# #manifest_json — every labeled element's provenance record keyed by
# element id in document order.
RSpec.describe "the label manifest (kaleidl/kaleidl-ruby#163)" do
  let(:record_keys) do
    %w[assignment reference hierarchical sequence_value position labeller_id anchor]
  end
  let(:profile) { Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml")) }
  let(:golden_root) { JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"] }
  let(:golden_manifest_path) { File.join(VECTORS, "expected", "golden-tree-manifest.json") }
  let(:golden_manifest) { JSON.parse(File.read(golden_manifest_path)) }

  let(:anchor_profile) { Kaleidl.load_profile(File.join(VECTORS, "profiles", "anchors_label_style.lml")) }
  let(:anchor_root) { JSON.parse(File.read(File.join(VECTORS, "documents", "anchors-tree.json")))["root"] }
  let(:anchor_manifest_path) { File.join(VECTORS, "expected", "anchors-tree-manifest.json") }
  let(:anchor_manifest) { JSON.parse(File.read(anchor_manifest_path)) }

  let(:report_root) do
    JSON.parse(File.read(File.join(VECTORS, "documents", "label-report-tree.json")))["root"]
  end

  # The non-empty element ids of a document tree, depth-first in document
  # order — the order the manifest keys its entries by.
  def document_ids(node, out = [])
    id = node["id"]
    out << id if id.is_a?(String) && !id.empty?
    (node["children"] || []).each { |child| document_ids(child, out) }
    out
  end

  def exhausted_profile
    Kaleidl.load_yaml(<<~YAML)
      schema: mn112/1
      instances:
      - name: DocContext
        type: LabelContext
        properties: { name: document }
      - name: Seq
        type: CharacterSequence
        properties:
          characters: ["A"]
          expansion_rule: "none"
      - name: NoteLabeller
        type: Labeller
        properties:
          id: note_labeller
          context: {ref: DocContext}
          type: note
          sequence: {ref: Seq}
          template: [ref: NoteTemplate]
      - name: NoteTemplate
        type: LabelTemplate
        properties: { pattern: "%n" }
    YAML
  end

  describe "Label#manifest" do
    it "returns the seven string-keyed provenance fields in order" do
      labels = Kaleidl::Engine.new(profile).label(golden_root).labels_by_element_id
      record = labels["scope"].manifest

      expect(record.keys).to eq(record_keys)
      expect(record).to eq(golden_manifest["scope"])
      expect(record).to eq(
        "assignment" => "1", "reference" => "Clause 1",
        "hierarchical" => "1", "sequence_value" => "1",
        "position" => 1, "labeller_id" => "clause_labeller",
        "anchor" => nil
      )
    end

    it "carries anchor when the labeller assigns one" do
      labels = Kaleidl::Engine.new(anchor_profile).label(anchor_root).labels_by_element_id

      expect(labels["c1"].manifest["anchor"]).to eq("clause-1")
      expect(labels["s1"].manifest["anchor"]).to be_nil
    end

    it "is a frozen, Ractor-shareable record" do
      record = Kaleidl::Engine.new(profile).label(golden_root)
        .labels_by_element_id["scope"].manifest

      expect(record).to be_frozen
      expect(record.values.select { |value| value.is_a?(String) }).to all(be_frozen)
      expect { record["assignment"] = "changed" }.to raise_error(FrozenError)
      expect(Ractor.shareable?(record)).to be(true) if defined?(Ractor)
    end
  end

  describe "Engine#manifest / #manifest_json" do
    it "is empty before any run" do
      engine = Kaleidl::Engine.new(profile)

      expect(engine.manifest).to eq({})
      expect(engine.manifest_json).to eq("{}\n")
    end

    it "returns every label's record keyed by element id in document order" do
      manifest = Kaleidl::Engine.new(profile).label(golden_root).manifest

      expect(manifest).to eq(golden_manifest)
      expect(manifest.keys)
        .to eq(document_ids(golden_root).select { |id| golden_manifest.key?(id) })
      manifest.each_value { |record| expect(record.keys).to eq(record_keys) }
    end

    it "prints the core manifest JSON byte-exact" do
      engine = Kaleidl::Engine.new(profile).label(golden_root)

      expect(engine.manifest_json).to eq(File.read(golden_manifest_path))
    end

    it "carries anchors in the manifest" do
      engine = Kaleidl::Engine.new(anchor_profile).label(anchor_root)

      expect(engine.manifest).to eq(anchor_manifest)
      expect(engine.manifest["c1"]["anchor"]).to eq("clause-1")
      expect(engine.manifest["e1"]["anchor"]).to be_nil
    end

    it "is a frozen, Ractor-shareable value" do
      engine = Kaleidl::Engine.new(profile).label(golden_root)
      manifest = engine.manifest
      json = engine.manifest_json

      expect(manifest).to be_frozen
      expect(manifest.values).to all(be_frozen)
      expect(json).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(manifest)).to be(true)
        expect(Ractor.shareable?(json)).to be(true)
      end
    end

    it "keeps a repeated id at its first position with the last label" do
      lml = <<~LML
        instance DocContext < LabelContext {
          name = "document"
        }
        instance ClauseLabeller < Labeller {
          id = "clause_labeller"
          context = ref:(DocContext)
          type = "clause"
          sequence = ref:(DecimalNumericSequence)
          template = [ref:(ClauseTemplate)]
        }
        instance ClauseTemplate < LabelTemplate {
          pattern = "%n"
        }
      LML
      tree = {
        "id" => "doc", "type" => "document", "context" => "DocContext",
        "children" => [
          { "id" => "dup", "type" => "clause" },
          { "id" => "other", "type" => "clause" },
          { "id" => "dup", "type" => "clause" }
        ]
      }

      manifest = Kaleidl::Engine.new(Kaleidl.load_lml(lml)).label(tree).manifest

      expect(manifest.keys).to eq(%w[dup other])
      expect(manifest["dup"]["assignment"]).to eq("3")
      expect(manifest["other"]["position"]).to eq(2)
    end

    it "recomputes on relabel, matching a fresh label of the edited tree" do
      root = JSON.parse(File.read(File.join(VECTORS, "documents", "anchors-tree.json")))["root"]
      engine = Kaleidl::Engine.new(anchor_profile).label(root)
      before = engine.manifest
      expect(before["c1"]["anchor"]).to eq("clause-1")

      replacement = {
        "type" => "clause", "id" => "c9", "context" => "ClauseContext",
        "children" => [{ "type" => "note", "id" => "n9" }]
      }
      edited = JSON.parse(JSON.generate(root))
      edited["children"][0] = replacement
      fresh = Kaleidl::Engine.new(anchor_profile).label(edited)

      engine.relabel([0], replacement)

      expect(engine.manifest).to eq(fresh.manifest)
      expect(engine.manifest).not_to eq(before)
      expect(engine.manifest.keys).to include("c9", "n9")
      expect(engine.manifest).not_to have_key("c1")
      expect(engine.manifest_json).to eq(fresh.manifest_json)
    end

    it "reflects label_report: a clean run equals label" do
      strict = Kaleidl::Engine.new(profile).label(golden_root)
      engine = Kaleidl::Engine.new(profile)
      report = engine.label_report(golden_root)

      expect(report.errors).to be_empty
      expect(engine.manifest).to eq(strict.manifest)
      expect(engine.manifest_json).to eq(strict.manifest_json)
    end

    it "is empty after a planning failure" do
      doc = {
        "id" => "doc", "type" => "document", "context" => "DocContext",
        "children" => [
          { "id" => "n1", "type" => "note" }, { "id" => "n2", "type" => "note" }
        ]
      }
      engine = Kaleidl::Engine.new(exhausted_profile)
      report = engine.label_report(doc)

      expect(report.errors.size).to eq(1)
      expect(report.result.manifest).to eq({})
      expect(report.result.manifest_json).to eq("{}\n")
      expect(engine.manifest).to eq({})
      expect(engine.manifest_json).to eq("{}\n")
    end
  end

  describe "Result#manifest / #manifest_json" do
    it "keys every rendered label's record by element id in document order" do
      report = Kaleidl::Engine.new(anchor_profile).label_report(anchor_root)

      expect(report.errors).to be_empty
      expect(report.result.manifest).to eq(anchor_manifest)
      expect(report.result.manifest_json).to eq(File.read(anchor_manifest_path))
    end

    it "keys a label_report's rendered elements only, in document order" do
      report = Kaleidl::Engine.new(anchor_profile).label_report(report_root)
      manifest = report.result.manifest

      expect(report.errors.map(&:element)).to eq(%w[r_no_target r_dangling])
      expect(manifest.keys).to eq(%w[c1 n1 r_good c2])
      expect(manifest.values.map { |record| record["anchor"] })
        .to eq(%w[clause-1 note-1 ref-2 clause-2])
      manifest.each_value { |record| expect(record.keys).to eq(record_keys) }
      expect(JSON.parse(report.result.manifest_json)).to eq(manifest)
    end

    it "is a frozen, Ractor-shareable value" do
      report = Kaleidl::Engine.new(anchor_profile).label_report(anchor_root)
      manifest = report.result.manifest

      expect(manifest).to be_frozen
      expect(manifest.values).to all(be_frozen)
      expect(report.result.manifest_json).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(manifest)).to be(true)
        expect(Ractor.shareable?(report.result.manifest_json)).to be(true)
      end
    end
  end
end
