# frozen_string_literal: true

require "spec_helper"

# The JSON-LD label manifest (kaleidl/kaleidl-ruby#169): the
# kaleidl-label-manifest-jsonld/1 projection of the label manifest —
# Result#manifest_jsonld / #manifest_jsonld_json and
# Engine#manifest_jsonld / #manifest_jsonld_json, plus the CLI form in
# cli_spec.rb.
RSpec.describe "the JSON-LD label manifest (kaleidl/kaleidl-ruby#169)" do
  let(:envelope_keys) { %w[@context @type schema labels] }
  let(:context_record) do
    {
      "@vocab" => "https://www.kaleidl.org/ns#",
      "labels" => { "@container" => "@list" },
    }
  end
  let(:entry_keys) do
    %w[@type element assignment reference hierarchical sequence_value position labeller_id anchor]
  end
  let(:manifest_keys) do
    %w[assignment reference hierarchical sequence_value position labeller_id anchor]
  end
  let(:profile) { Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml")) }
  let(:golden_root) { JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"] }
  let(:golden_manifest) do
    JSON.parse(File.read(File.join(VECTORS, "expected", "golden-tree-manifest.json")))
  end
  let(:anchor_profile) { Kaleidl.load_profile(File.join(VECTORS, "profiles", "anchors_label_style.lml")) }
  let(:anchor_root) { JSON.parse(File.read(File.join(VECTORS, "documents", "anchors-tree.json")))["root"] }
  let(:anchor_manifest) do
    JSON.parse(File.read(File.join(VECTORS, "expected", "anchors-tree-manifest.json")))
  end
  let(:report_root) do
    JSON.parse(File.read(File.join(VECTORS, "documents", "label-report-tree.json")))["root"]
  end
  let(:empty_envelope) do
    {
      "@context" => context_record,
      "@type" => "LabelManifest",
      "schema" => "kaleidl-label-manifest-jsonld/1",
      "labels" => [],
    }
  end
  let(:empty_envelope_json) do
    <<~JSON
      {
        "@context": {
          "@vocab": "https://www.kaleidl.org/ns#",
          "labels": {
            "@container": "@list"
          }
        },
        "@type": "LabelManifest",
        "schema": "kaleidl-label-manifest-jsonld/1",
        "labels": []
      }
    JSON
  end

  describe "Result#manifest_jsonld" do
    it "projects the golden-tree manifest in manifest order with the fixed key order" do
      report = Kaleidl::Engine.new(profile).label_report(golden_root)
      jsonld = report.result.manifest_jsonld

      expect(report.errors).to be_empty
      expect(jsonld.keys).to eq(envelope_keys)
      expect(jsonld["@context"].keys).to eq(%w[@vocab labels])
      expect(jsonld["@context"]).to eq(context_record)
      expect(jsonld["@type"]).to eq("LabelManifest")
      expect(jsonld["schema"]).to eq("kaleidl-label-manifest-jsonld/1")
      expect(jsonld["labels"].map { |entry| entry["element"] }).to eq(golden_manifest.keys)
      jsonld["labels"].each do |entry|
        expect(entry.keys).to eq(entry_keys)
        expect(entry["@type"]).to eq("ElementLabel")
        expect(entry.slice(*manifest_keys)).to eq(golden_manifest[entry["element"]])
        expect(entry["position"]).to be_a(Integer)
        expect(entry).to have_key("anchor")
      end
      expect(jsonld["labels"].first).to eq(
        "@type" => "ElementLabel", "element" => "scope",
        "assignment" => "1", "reference" => "Clause 1",
        "hierarchical" => "1", "sequence_value" => "1",
        "position" => 1, "labeller_id" => "clause_labeller",
        "anchor" => nil
      )
    end

    it "prints the JSON-LD envelope as pretty JSON with a trailing newline" do
      report = Kaleidl::Engine.new(profile).label_report(golden_root)
      json = report.result.manifest_jsonld_json

      expect(json).to eq("#{JSON.pretty_generate(report.result.manifest_jsonld)}\n")
      expect(json).to start_with(<<~JSON)
        {
          "@context": {
            "@vocab": "https://www.kaleidl.org/ns#",
            "labels": {
              "@container": "@list"
            }
          },
          "@type": "LabelManifest",
          "schema": "kaleidl-label-manifest-jsonld/1",
          "labels": [
            {
              "@type": "ElementLabel",
              "element": "scope",
              "assignment": "1",
              "reference": "Clause 1",
              "hierarchical": "1",
              "sequence_value": "1",
              "position": 1,
              "labeller_id": "clause_labeller",
              "anchor": null
            },
      JSON
      expect(JSON.parse(json)).to eq(report.result.manifest_jsonld)
    end

    it "carries anchors present and absent in every entry" do
      report = Kaleidl::Engine.new(anchor_profile).label_report(anchor_root)
      jsonld = report.result.manifest_jsonld
      entries = jsonld["labels"].to_h { |entry| [entry["element"], entry] }

      expect(entries.keys).to eq(anchor_manifest.keys)
      expect(entries["c1"]["anchor"]).to eq("clause-1")
      expect(entries["s1"]["anchor"]).to be_nil
      expect(entries["s1"].keys).to eq(entry_keys)
      expect(entries["s1"]).to have_key("anchor")
      expect(report.result.manifest_jsonld_json).to include("\"anchor\": \"clause-1\"")
      expect(report.result.manifest_jsonld_json).to include("\"anchor\": null")
    end

    it "projects only a label_report's rendered elements, in document order" do
      report = Kaleidl::Engine.new(anchor_profile).label_report(report_root)
      elements = report.result.manifest_jsonld["labels"].map { |entry| entry["element"] }

      expect(report.errors.map(&:element)).to eq(%w[r_no_target r_dangling])
      expect(elements).to eq(%w[c1 n1 r_good c2])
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

      labels = Kaleidl::Engine.new(Kaleidl.load_lml(lml)).label(tree).manifest_jsonld["labels"]

      expect(labels.map { |entry| entry["element"] }).to eq(%w[dup other])
      expect(labels[0]["assignment"]).to eq("3")
      expect(labels[1]["position"]).to eq(2)
    end

    it "emits the empty envelope for an empty manifest" do
      result = Kaleidl::Result.new

      expect(result.manifest_jsonld).to eq(empty_envelope)
      expect(result.manifest_jsonld.keys).to eq(envelope_keys)
      expect(result.manifest_jsonld["@context"].keys).to eq(%w[@vocab labels])
      expect(result.manifest_jsonld["labels"]).to eq([])
      expect(result.manifest_jsonld_json).to eq(empty_envelope_json)
    end

    it "emits the empty envelope for a run that labels no element" do
      doc = { "id" => "doc", "type" => "document", "context" => "DocumentContext" }
      report = Kaleidl::Engine.new(profile).label_report(doc)

      expect(report.errors).to be_empty
      expect(report.result.manifest).to eq({})
      expect(report.result.manifest_jsonld).to eq(empty_envelope)
      expect(report.result.manifest_jsonld_json).to eq(empty_envelope_json)
    end

    it "is a frozen, Ractor-shareable value" do
      report = Kaleidl::Engine.new(anchor_profile).label_report(anchor_root)
      jsonld = report.result.manifest_jsonld
      json = report.result.manifest_jsonld_json

      expect(jsonld).to be_frozen
      expect(jsonld["@context"]).to be_frozen
      expect(jsonld["@context"]["labels"]).to be_frozen
      expect(jsonld["labels"]).to be_frozen
      jsonld["labels"].each do |entry|
        expect(entry).to be_frozen
        entry.each_value { |value| expect(value).to be_frozen if value.is_a?(String) }
      end
      expect(json).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(jsonld)).to be(true)
        expect(Ractor.shareable?(json)).to be(true)
      end
    end
  end

  describe "Engine#manifest_jsonld / #manifest_jsonld_json" do
    it "is the empty envelope before any run" do
      engine = Kaleidl::Engine.new(profile)

      expect(engine.manifest_jsonld).to eq(empty_envelope)
      expect(engine.manifest_jsonld.keys).to eq(envelope_keys)
      expect(engine.manifest_jsonld_json).to eq(empty_envelope_json)
    end

    it "equals the Result's JSON-LD manifest and JSON for a clean run" do
      engine = Kaleidl::Engine.new(profile).label(golden_root)
      report = Kaleidl::Engine.new(profile).label_report(golden_root)

      expect(engine.manifest_jsonld).to eq(report.result.manifest_jsonld)
      expect(engine.manifest_jsonld_json).to eq(report.result.manifest_jsonld_json)
      expect(engine.manifest_jsonld["labels"].map { |entry| entry["element"] })
        .to eq(golden_manifest.keys)
    end

    it "equals the Result's JSON-LD manifest and JSON after label_report" do
      engine = Kaleidl::Engine.new(anchor_profile)
      report = engine.label_report(anchor_root)

      expect(report.errors).to be_empty
      expect(engine.manifest_jsonld).to eq(report.result.manifest_jsonld)
      expect(engine.manifest_jsonld_json).to eq(report.result.manifest_jsonld_json)
      expect(engine.manifest_jsonld["labels"].map { |entry| entry["element"] })
        .to eq(anchor_manifest.keys)
    end

    it "recomputes on relabel, matching a fresh label of the edited tree" do
      engine = Kaleidl::Engine.new(anchor_profile).label(anchor_root)
      replacement = {
        "type" => "clause", "id" => "c9", "context" => "ClauseContext",
        "children" => [{ "type" => "note", "id" => "n9" }]
      }
      edited = JSON.parse(JSON.generate(anchor_root))
      edited["children"][0] = replacement
      fresh = Kaleidl::Engine.new(anchor_profile).label(edited)

      engine.relabel([0], replacement)

      expect(engine.manifest_jsonld).to eq(fresh.manifest_jsonld)
      expect(engine.manifest_jsonld_json).to eq(fresh.manifest_jsonld_json)
      expect(engine.manifest_jsonld["labels"].map { |entry| entry["element"] })
        .to include("c9", "n9")
    end

    it "is a frozen, Ractor-shareable value" do
      engine = Kaleidl::Engine.new(anchor_profile).label(anchor_root)
      jsonld = engine.manifest_jsonld
      json = engine.manifest_jsonld_json

      expect(jsonld).to be_frozen
      expect(json).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(jsonld)).to be(true)
        expect(Ractor.shareable?(json)).to be(true)
      end
    end
  end
end
