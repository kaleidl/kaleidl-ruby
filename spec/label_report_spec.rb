# frozen_string_literal: true

require "spec_helper"
require "precono"

# Error-tolerant labeling (kaleidl/kaleidl-rs#136): Engine#label_report
# runs the same plan as Engine#label, records each failing element as a
# LabelError (code from the Precono Error mapping, element nil when it
# has no id) and omits it from the result, continuing for the rest.
# Errors are in document/plan order; a clean run equals label.
RSpec.describe "error-tolerant labeling (kaleidl/kaleidl-rs#136)" do
  def el(type, id, context: nil, target: nil, children: [])
    Kaleidl::ContentElement.new(
      type: type, id: id, context: context, target: target, children: children
    )
  end

  # A profile with a document context: clauses labeled "%n" (global
  # "Clause %n"), notes "NOTE" (no sequence), and refs whose template is
  # +ref_pattern+ (a `%target…` user).
  def target_profile(ref_pattern)
    Kaleidl.load_yaml(<<~YAML)
      schema: mn112/1
      instances:
      - name: DocContext
        type: LabelContext
        properties: { name: document }
      - name: ClauseLabeller
        type: Labeller
        properties:
          id: clause_labeller
          context: {ref: DocContext}
          type: clause
          sequence: {ref: DecimalNumericSequence}
          template: [ref: ClauseTemplate]
          global_template: [ref: ClauseGlobalTemplate]
      - name: RefLabeller
        type: Labeller
        properties:
          id: ref_labeller
          context: {ref: DocContext}
          type: ref
          template: [ref: RefTemplate]
      - name: NoteLabeller
        type: Labeller
        properties:
          id: note_labeller
          context: {ref: DocContext}
          type: note
          template: [ref: NoteTemplate]
      - name: ClauseTemplate
        type: LabelTemplate
        properties: { pattern: "%n" }
      - name: ClauseGlobalTemplate
        type: LabelTemplate
        properties: { pattern: "Clause %n" }
      - name: RefTemplate
        type: LabelTemplate
        properties: { pattern: #{JSON.generate(ref_pattern)} }
      - name: NoteTemplate
        type: LabelTemplate
        properties: { pattern: "NOTE" }
    YAML
  end

  def assert_valid_diagnostic(diagnostic)
    expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
    expect(
      Precono.validate_with_registry(
        "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
      ),
    ).to be_empty
  end

  describe "a clean run" do
    it "equals label()" do
      profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml"))
      root = JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"]

      strict = Kaleidl::Engine.new(profile).label(root)
      engine = Kaleidl::Engine.new(profile)
      report = engine.label_report(root)

      expect(report).to be_a(Kaleidl::LabelReport)
      expect(report.errors).to eq([])
      expect(report.result).to be_a(Kaleidl::Result)
      expect(report.labels_by_element_id).to eq(strict.labels_by_element_id)
      expect(report.anchors_by_element_id).to eq(strict.anchors_by_element_id)
      expect(report.result.labels_by_element_id).to eq(strict.labels_by_element_id)
      expect(engine.labels_by_element_id).to eq(strict.labels_by_element_id)
      expect(engine.anchors_by_element_id).to eq(strict.anchors_by_element_id)
      expect(report).to be_frozen
      expect(report.errors).to be_frozen
      expect(report.result).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(report)).to be(true)
      end
    end

    it "keeps LML and YAML profiles identical" do
      lml = Kaleidl.load_lml(<<~LML)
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
      tree = el("document", "doc", context: "DocContext", children: [el("clause", "c1")])

      report = Kaleidl::Engine.new(lml).label_report(tree)

      expect(report.errors).to be_empty
      expect(report.labels_by_element_id["c1"].value).to eq("1")
    end

    it "carries anchors in the report result like label()" do
      profile = Kaleidl.load_lml(<<~LML)
        instance DocContext < LabelContext {
          name = "document"
        }
        instance ClauseLabeller < Labeller {
          id = "clause_labeller"
          context = ref:(DocContext)
          type = "clause"
          sequence = ref:(DecimalNumericSequence)
          template = [ref:(ClauseTemplate)]
          anchor = "clause-%h"
        }
        instance ClauseTemplate < LabelTemplate {
          pattern = "%n"
        }
      LML
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("clause", "c2")
      ])

      strict = Kaleidl::Engine.new(profile).label(tree)
      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors).to be_empty
      expect(report.anchors_by_element_id).to eq(strict.anchors_by_element_id)
      expect(report.anchors_by_element_id).to eq("c1" => "clause-1", "c2" => "clause-2")
      expect(report.result.anchors_by_element_id).to eq(report.anchors_by_element_id)
    end

    it "labels with the host label catalog like label()" do
      fr_profile = Kaleidl.load_profile(
        File.join(VECTORS, "profiles", "mn112a-label-style.yaml")
      )
      doc = JSON.parse(File.read(File.join(VECTORS, "documents", "mn112a-tree.json")))
      table = JSON.parse(File.read(File.join(VECTORS, "documents", "labels-fr.json")))

      strict = Kaleidl::Engine.new(fr_profile, table).label(doc["root"])
      report = Kaleidl::Engine.new(fr_profile, table).label_report(doc["root"])

      expect(report.errors).to be_empty
      expect(report.labels_by_element_id).to eq(strict.labels_by_element_id)
    end
  end

  describe "per-element failures" do
    it "fails only the element whose template needs a target it does not have" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("ref", "r1"),
        el("ref", "r2", target: "c1"), el("clause", "c2")
      ])

      engine = Kaleidl::Engine.new(profile)
      report = engine.label_report(tree)

      expect(report.errors.size).to eq(1)
      error = report.errors.first
      expect(error).to be_a(Kaleidl::LabelError)
      expect(error.element).to eq("r1")
      expect(error.code).to eq("KALEIDL_RESOLUTION_ERROR")
      expect(error.message).to include("uses %target but the element has no target")

      labels = report.labels_by_element_id
      expect(labels).not_to have_key("r1")
      expect(labels["c1"].value).to eq("1")
      expect(labels["c2"].value).to eq("2")
      expect(labels["r2"].value).to eq("Clause 1")
      expect(labels.size).to eq(3)
      expect(engine.labels_by_element_id.size).to eq(3)
    end

    it "fails a ref whose target id does not resolve" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"),
        el("ref", "r_bad", target: "ghost"),
        el("ref", "r_good", target: "c1")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.size).to eq(1)
      error = report.errors.first
      expect(error.element).to eq("r_bad")
      expect(error.code).to eq("KALEIDL_RESOLUTION_ERROR")
      expect(error.message).to include('target reference names no labeled element: "ghost"')

      labels = report.labels_by_element_id
      expect(labels).not_to have_key("r_bad")
      expect(labels["r_good"].value).to eq("Clause 1")
      expect(labels["c1"].value).to eq("1")
    end

    it "fails %target_h on a target without a hierarchical label" do
      profile = target_profile("%target_h")
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("note", "n1"),
        el("ref", "r_note", target: "n1"), el("ref", "r_clause", target: "c1")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.size).to eq(1)
      error = report.errors.first
      expect(error.element).to eq("r_note")
      expect(error.code).to eq("KALEIDL_RESOLUTION_ERROR")
      expect(error.message)
        .to include('%target_h but the target element "n1" has no hierarchical label')
      labels = report.labels_by_element_id
      expect(labels).not_to have_key("r_note")
      expect(labels["r_clause"].value).to eq("1")
      expect(labels["n1"].value).to eq("NOTE")
    end

    it "fails every element in a cyclic target reference" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"),
        el("ref", "a", target: "b"), el("ref", "b", target: "a"),
        el("ref", "good", target: "c1")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.map(&:element)).to eq(%w[a b])
      report.errors.each do |error|
        expect(error.code).to eq("KALEIDL_RESOLUTION_ERROR")
        expect(error.message).to include("cyclic target reference")
      end
      labels = report.labels_by_element_id
      expect(labels).not_to have_key("a")
      expect(labels).not_to have_key("b")
      expect(labels["good"].value).to eq("Clause 1")
    end

    it "fails an element depending on a failed element's target" do
      # c_bad renders its own label, but its anchor uses %target_h on a
      # note (no hierarchical label) — it fails during target resolution.
      # The ref targeting c_bad resolves c_bad's label first, then fails
      # once c_bad is omitted from the labeled set.
      profile = Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: DocContext
          type: LabelContext
          properties: { name: document }
        - name: ClauseLabeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: DocContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
            global_template: [ref: ClauseGlobalTemplate]
            anchor: "anchor-%target_h"
        - name: RefLabeller
          type: Labeller
          properties:
            id: ref_labeller
            context: {ref: DocContext}
            type: ref
            template: [ref: RefTemplate]
        - name: NoteLabeller
          type: Labeller
          properties:
            id: note_labeller
            context: {ref: DocContext}
            type: note
            template: [ref: NoteTemplate]
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
        - name: ClauseGlobalTemplate
          type: LabelTemplate
          properties: { pattern: "Clause %n" }
        - name: RefTemplate
          type: LabelTemplate
          properties: { pattern: "%target" }
        - name: NoteTemplate
          type: LabelTemplate
          properties: { pattern: "NOTE" }
      YAML
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c_bad", target: "n1"),
        el("note", "n1"),
        el("ref", "dep", target: "c_bad"),
        el("clause", "c_ok", target: "c_ok")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.map(&:element)).to eq(%w[c_bad dep])
      expect(report.errors.map(&:code)).to eq(%w[KALEIDL_RESOLUTION_ERROR KALEIDL_RESOLUTION_ERROR])
      expect(report.errors[0].message)
        .to include('%target_h but the target element "n1"')
      expect(report.errors[1].message)
        .to include('target reference names no labeled element: "c_bad"')
      labels = report.labels_by_element_id
      expect(labels).not_to have_key("c_bad")
      expect(labels).not_to have_key("dep")
      expect(labels["n1"].value).to eq("NOTE")
      expect(labels["c_ok"].value).to eq("2")
      expect(labels["c_ok"].anchor).to eq("anchor-2")
    end

    it "reports a nil element for an id-less failing element" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("ref", "")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.size).to eq(1)
      error = report.errors.first
      expect(error.element).to be_nil
      expect(error.code).to eq("KALEIDL_RESOLUTION_ERROR")
      expect(error.message).to include("uses %target but the element has no target")
    end

    it "reports an unknown condition type as KALEIDL_ERROR per element" do
      profile = Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: DocContext
          type: LabelContext
          properties: { name: document }
        - name: ClauseLabeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: DocContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
        - name: BadLabeller
          type: Labeller
          properties:
            id: bad_labeller
            context: {ref: DocContext}
            type: bad
            template: [ref: BadTemplate]
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
        - name: BadTemplate
          type: LabelTemplate
          properties:
            pattern: "BAD"
            condition: { type: "element_count_gte", threshold: 1 }
      YAML
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("bad", "b1")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.size).to eq(1)
      expect(report.errors.first.element).to eq("b1")
      expect(report.errors.first.code).to eq("KALEIDL_ERROR")
      expect(report.errors.first.message).to include("unknown label context condition type")
      expect(report.labels_by_element_id["c1"].value).to eq("1")
    end

    it "orders errors by the document plan" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("ref", "first", target: "ghost"),
        el("ref", "second"),
        el("ref", "third", target: "ghost2")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.map(&:element)).to eq(%w[first second third])
      expect(report.errors.map(&:code)).to all(eq("KALEIDL_RESOLUTION_ERROR"))
      expect(report.labels_by_element_id).to be_empty
    end

    it "does not let failed elements consume collision suffixes" do
      # Three clauses render the same anchor "dup"; the middle one fails
      # its own template (an unknown condition), so the two that succeed
      # take "dup" and "dup-2" — the failed element reserves nothing.
      profile = Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: DocContext
          type: LabelContext
          properties: { name: document }
        - name: GoodLabeller
          type: Labeller
          properties:
            id: good_labeller
            context: {ref: DocContext}
            type: good
            sequence: {ref: DecimalNumericSequence}
            template: [ref: GoodTemplate]
            anchor: "dup"
        - name: BadLabeller
          type: Labeller
          properties:
            id: bad_labeller
            context: {ref: DocContext}
            type: bad
            sequence: {ref: DecimalNumericSequence}
            template: [ref: BadTemplate]
            anchor: "dup"
        - name: GoodTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
        - name: BadTemplate
          type: LabelTemplate
          properties:
            pattern: "%n"
            condition: { type: "element_count_gte", threshold: 1 }
      YAML
      tree = el("document", "doc", context: "DocContext", children: [
        el("good", "g1"), el("bad", "b1"), el("good", "g2")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.errors.map(&:element)).to eq(%w[b1])
      anchors = report.anchors_by_element_id
      expect(anchors["g1"]).to eq("dup")
      expect(anchors["g2"]).to eq("dup-2")
      expect(anchors).not_to have_key("b1")
    end
  end

  describe "planning failures" do
    it "returns an empty result and one element-less error" do
      # An exhausted character sequence fails during planning (the walk
      # plans sequence values), so the report has no labels at all.
      profile = Kaleidl.load_yaml(<<~YAML)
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
      tree = el("document", "doc", context: "DocContext", children: [
        el("note", "n1"), el("note", "n2")
      ])

      engine = Kaleidl::Engine.new(profile)
      report = engine.label_report(tree)

      expect(report.errors.size).to eq(1)
      error = report.errors.first
      expect(error.element).to be_nil
      expect(error.code).to eq("KALEIDL_SEQUENCE_EXHAUSTED")
      expect(report.result.labels_by_element_id).to be_empty
      expect(report.result.anchors_by_element_id).to be_empty
      expect(report.labels_by_element_id).to be_empty
      expect(engine.labels_by_element_id).to be_empty
    end
  end

  describe "diagnostics" do
    it "maps a LabelError to a public Precono diagnostic with the element metadata" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("ref", "r1")
      ])

      report = Kaleidl::Engine.new(profile).label_report(tree)
      error = report.errors.first
      diagnostic = error.diagnostic

      expect(diagnostic).to be_a(Precono::Diagnostic)
      expect(diagnostic.code).to eq("KALEIDL_RESOLUTION_ERROR")
      expect(diagnostic.severity).to eq("error")
      expect(diagnostic.source).to eq("kaleidl")
      expect(diagnostic.message).to eq(error.message)
      expect(diagnostic.metadata).to eq("kaleidl.element" => "r1")
      expect(diagnostic.classification).to eq("public")
      assert_valid_diagnostic(diagnostic)
    end

    it "omits the element metadata for an id-less failure" do
      error = Kaleidl::LabelError.new(
        element: nil, code: "KALEIDL_SEQUENCE_EXHAUSTED", message: "past the end"
      )
      diagnostic = Kaleidl.label_error_diagnostic(error)

      expect(diagnostic.code).to eq("KALEIDL_SEQUENCE_EXHAUSTED")
      expect(diagnostic.metadata).to be_nil
      assert_valid_diagnostic(diagnostic)
    end

    it "returns the report's diagnostics in order" do
      profile = target_profile("%target")
      tree = el("document", "doc", context: "DocContext", children: [
        el("ref", "first", target: "ghost"), el("ref", "second")
      ])
      report = Kaleidl::Engine.new(profile).label_report(tree)

      expect(report.diagnostics.map(&:code))
        .to eq(["KALEIDL_RESOLUTION_ERROR", "KALEIDL_RESOLUTION_ERROR"])
      expect(report.diagnostics.map { |d| d.metadata["kaleidl.element"] })
        .to eq(%w[first second])
      expect(Kaleidl.label_error_diagnostics(report.errors)).to eq(report.diagnostics)
    end
  end

  it "refuses relabel after label_report (no completed label session)" do
    profile = target_profile("%target")
    tree = el("document", "doc", context: "DocContext", children: [el("clause", "c1")])
    engine = Kaleidl::Engine.new(profile)
    engine.label_report(tree)

    expect { engine.relabel([], tree) }
      .to raise_error(Kaleidl::Error, /relabel requires a completed label/)
  end
end
