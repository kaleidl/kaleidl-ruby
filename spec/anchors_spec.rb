# frozen_string_literal: true

require "spec_helper"

# Anchors (kaleidl/kaleidl-rs#136): a labeller's optional `anchor`
# template renders with the label-template bindings, is unique per
# document (collisions suffixed `-2`, `-3`, ...), is carried by `Label`
# and the manifest, and relabel recomputes it so the incremental result
# equals a fresh label.
RSpec.describe "anchors (kaleidl/kaleidl-rs#136)" do
  ANCHOR_LML = <<~LML
    instance DocumentContext < LabelContext {
      name = "document"
    }

    instance ClauseContext < LabelContext {
      name = "clause"
    }

    instance ClauseLabeller < Labeller {
      id = "clause_labeller"
      context = ref:(DocumentContext)
      type = "clause"
      sequence = ref:(DecimalNumericSequence)
      template = [ref:(ClauseTemplate)]
      global_template = [ref:(ClauseGlobalTemplate)]
      anchor = "clause-%h"
    }

    instance SubclauseLabeller < Labeller {
      id = "subclause_labeller"
      context = ref:(ClauseContext)
      type = "subclause"
      parent = ref:(ClauseLabeller)
      sequence = ref:(DecimalNumericSequence)
      template = [ref:(SubclauseTemplate)]
      anchor = "sub-%h-n-%n-pn-%pn-parent-%parent-self-%self"
    }

    instance NoteLabeller < Labeller {
      id = "note_labeller"
      context = ref:(ClauseContext)
      type = "note"
      template = [ref:(NoteTemplate)]
      anchor = "note-of-%parent-self-%self"
    }

    instance ClauseTemplate < LabelTemplate {
      pattern = "%n"
    }

    instance ClauseGlobalTemplate < LabelTemplate {
      pattern = "Clause %n"
    }

    instance SubclauseTemplate < LabelTemplate {
      pattern = "%pn.%n"
    }

    instance NoteTemplate < LabelTemplate {
      pattern = "NOTE"
    }
  LML

  ANCHOR_YAML = <<~YAML
    schema: mn112/1
    instances:
    - name: DocumentContext
      type: LabelContext
      properties: { name: document }
    - name: ClauseContext
      type: LabelContext
      properties: { name: clause }
    - name: ClauseLabeller
      type: Labeller
      properties:
        id: clause_labeller
        context: {ref: DocumentContext}
        type: clause
        sequence: {ref: DecimalNumericSequence}
        template: [ref: ClauseTemplate]
        global_template: [ref: ClauseGlobalTemplate]
        anchor: "clause-%h"
    - name: SubclauseLabeller
      type: Labeller
      properties:
        id: subclause_labeller
        context: {ref: ClauseContext}
        type: subclause
        parent: {ref: ClauseLabeller}
        sequence: {ref: DecimalNumericSequence}
        template: [ref: SubclauseTemplate]
        anchor: "sub-%h-n-%n-pn-%pn-parent-%parent-self-%self"
    - name: NoteLabeller
      type: Labeller
      properties:
        id: note_labeller
        context: {ref: ClauseContext}
        type: note
        template: [ref: NoteTemplate]
        anchor: "note-of-%parent-self-%self"
    - name: ClauseTemplate
      type: LabelTemplate
      properties: { pattern: "%n" }
    - name: ClauseGlobalTemplate
      type: LabelTemplate
      properties: { pattern: "Clause %n" }
    - name: SubclauseTemplate
      type: LabelTemplate
      properties: { pattern: "%pn.%n" }
    - name: NoteTemplate
      type: LabelTemplate
      properties: { pattern: "NOTE" }
  YAML

  def el(type, id, context: nil, number: nil, target: nil, children: [])
    Kaleidl::ContentElement.new(
      type: type, id: id, context: context, number: number,
      target: target, children: children
    )
  end

  def numbered(type, id, context, number)
    el(type, id, context: context, number: number)
  end

  # A clause declaring the clause context, with subclauses (inheriting
  # their carrier clause) and a note.
  def clause_tree
    el("document", "doc", context: "DocumentContext", children: [
      el("clause", "c1", context: "ClauseContext", children: [
        el("subclause", "s1"), el("subclause", "s2"), el("note", "n1")
      ]),
      el("clause", "c2", context: "ClauseContext", children: [
        el("subclause", "s3")
      ])
    ])
  end

  def labels_of(profile, tree, labels = {})
    Kaleidl::Engine.new(profile, labels).label(tree)
  end

  let(:profile) { Kaleidl.load_lml(ANCHOR_LML) }

  describe "rendering" do
    it "renders anchors with the label-template bindings" do
      engine = labels_of(profile, clause_tree)
      labels = engine.labels_by_element_id
      anchors = engine.anchors_by_element_id

      # Clause: anchor = "clause-%h"; h is the hierarchical path.
      expect(labels["c1"].anchor).to eq("clause-1")
      expect(labels["c2"].anchor).to eq("clause-2")
      expect(anchors["c1"]).to eq("clause-1")
      expect(anchors["c2"]).to eq("clause-2")

      # Subclause: n, pn, h, parent and self bind as in the label
      # templates — self is the rendered local label, parent the carrier
      # clause's global label.
      expect(labels["s1"].value).to eq("1.1")
      expect(labels["s2"].value).to eq("1.2")
      expect(labels["s1"].anchor).to eq("sub-1.1-n-1-pn-1-parent-Clause 1-self-1.1")
      expect(labels["s2"].anchor).to eq("sub-1.2-n-2-pn-1-parent-Clause 1-self-1.2")
      expect(labels["s3"].anchor).to eq("sub-2.1-n-1-pn-2-parent-Clause 2-self-2.1")
      # The note's template uses no sequence; parent is its clause's
      # global label, self its local label.
      expect(labels["n1"].value).to eq("NOTE")
      expect(labels["n1"].anchor).to eq("note-of-Clause 1-self-NOTE")
      expect(anchors.size).to eq(6)
      # The unlabeled document root has no entry and no anchor.
      expect(anchors).not_to have_key("doc")
    end

    it "gives the same labels and anchors from the LML and YAML realizations" do
      lml = labels_of(Kaleidl.load_lml(ANCHOR_LML), clause_tree)
      yaml = labels_of(Kaleidl.load_yaml(ANCHOR_YAML), clause_tree)

      expect(yaml.labels_by_element_id).to eq(lml.labels_by_element_id)
      expect(yaml.anchors_by_element_id).to eq(lml.anchors_by_element_id)
    end

    it "starts empty before any run" do
      expect(Kaleidl::Engine.new(profile).anchors_by_element_id).to eq({})
    end

    it "returns a frozen, Ractor-shareable anchors map" do
      skip "Ractor is not available on this Ruby" unless defined?(Ractor)

      engine = labels_of(profile, clause_tree)
      anchors = engine.anchors_by_element_id

      expect(anchors).to be_frozen
      expect(anchors.values).to all(be_frozen)
      expect(Ractor.shareable?(anchors)).to be(true)
      expect { anchors["c1"] = "changed" }.to raise_error(FrozenError)
    end
  end

  describe "uniqueness" do
    let(:duplicate_profile) do
      Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: ClauseContext
          type: LabelContext
          properties: { name: clause }
        - name: ClauseLabeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: ClauseContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
            anchor: "dup"
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
      YAML
    end

    it "suffixes colliding anchors -2, -3, ... in document order" do
      tree = el("document", "doc", children: %w[a b c].map do |id|
        el("clause", id, context: "ClauseContext")
      end)

      anchors = labels_of(duplicate_profile, tree).anchors_by_element_id

      expect(anchors["a"]).to eq("dup")
      expect(anchors["b"]).to eq("dup-2")
      expect(anchors["c"]).to eq("dup-3")
    end

    it "keeps the first occurrence and skips names already used by a suffixed anchor" do
      profile = Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: ClauseContext
          type: LabelContext
          properties: { name: clause }
        - name: ClauseLabeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: ClauseContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
            anchor: "%n"
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
      YAML
      # Four clauses whose rendered anchors are "a", "a", "a-2", "a":
      # the second takes "a-2"; the third rendered "a-2" collides with it
      # and takes "a-2-2"; the fourth skips the used "a-2" and takes
      # "a-3".
      tree = el("document", "doc", children: [
        numbered("clause", "c1", "ClauseContext", "a"),
        numbered("clause", "c2", "ClauseContext", "a"),
        numbered("clause", "c3", "ClauseContext", "a-2"),
        numbered("clause", "c4", "ClauseContext", "a")
      ])

      engine = labels_of(profile, tree)
      anchors = engine.anchors_by_element_id

      expect(anchors["c1"]).to eq("a")
      expect(anchors["c2"]).to eq("a-2")
      expect(anchors["c3"]).to eq("a-2-2")
      expect(anchors["c4"]).to eq("a-3")
      expect(engine.labels_by_element_id["c3"].anchor).to eq("a-2-2")
    end

    it "assigns no anchor when the pattern renders empty" do
      profile = Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: ClauseContext
          type: LabelContext
          properties: { name: clause }
        - name: EmptyAnchorLabeller
          type: Labeller
          properties:
            id: empty_anchor
            context: {ref: ClauseContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
            anchor: ""
        - name: ParentAnchorLabeller
          type: Labeller
          properties:
            id: parent_anchor
            context: {ref: ClauseContext}
            type: subclause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
            anchor: "%parent"
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
      YAML
      tree = el("clause", "c1", context: "ClauseContext", children: [
        el("subclause", "s1", context: "ClauseContext")
      ])

      engine = labels_of(profile, tree)
      labels = engine.labels_by_element_id

      # The empty pattern renders empty; %parent on a self-associated
      # element binds nothing and renders empty too — no anchor, no error.
      expect(labels["c1"].anchor).to be_nil
      expect(labels["s1"].anchor).to be_nil
      expect(engine.anchors_by_element_id).to be_empty
    end

    it "assigns no anchor for labellers without an anchor and keeps anchors nilable" do
      golden = Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml"))
      root = JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"]

      engine = Kaleidl::Engine.new(golden).label(root)

      expect(engine.anchors_by_element_id).to be_empty
      expect(engine.labels_by_element_id.values.map(&:anchor).uniq).to eq([nil])
    end

    it "omits id-less elements and takes the last anchor of a repeated id" do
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
            anchor: "clause-%n"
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
        - name: NoteTemplate
          type: LabelTemplate
          properties: { pattern: "NOTE" }
      YAML
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "x"), el("clause", ""), el("clause", "x"),
        el("clause", "mixed"), el("note", "mixed")
      ])

      anchors = labels_of(profile, tree).anchors_by_element_id

      # Four clauses number 1..4; the second "x" clause takes the last
      # anchor, and the note after "mixed" carries no anchor.
      expect(anchors["x"]).to eq("clause-3")
      expect(anchors["mixed"]).to eq("clause-4")
      expect(anchors).not_to have_key("")
      expect(anchors).not_to have_key("doc")
      expect(anchors.size).to eq(2)
    end
  end

  describe "profile round-trip" do
    it "carries the anchor property through LML, to-lml and the compiled form" do
      lml_profile = Kaleidl.load_lml(ANCHOR_LML)
      yaml_profile = Kaleidl.load_yaml(ANCHOR_YAML)

      expect(yaml_profile.to_lml).to eq(lml_profile.to_lml)
      expect(lml_profile.to_lml).to include('anchor = "clause-%h"')
      expect(Kaleidl.load_lml(lml_profile.to_lml)).to eq(lml_profile)
      expect(Kaleidl.load_profile_compiled(lml_profile.to_compiled)).to eq(lml_profile)
    end
  end

  describe "#relabel" do
    it "recomputes anchors like a fresh label" do
      tree = clause_tree
      replacement = el("clause", "c1", context: "ClauseContext", children: [
        el("subclause", "s0"), el("subclause", "s1"),
        el("subclause", "s2"), el("note", "n1")
      ])
      edited = el("document", "doc", context: "DocumentContext", children: [
        replacement, tree.children[1]
      ])
      full = labels_of(profile, edited)

      engine = labels_of(profile, tree)
      expect(engine.relabel([0], replacement)).to be(engine)
      expect(engine.labels_by_element_id).to eq(full.labels_by_element_id)
      expect(engine.anchors_by_element_id).to eq(full.anchors_by_element_id)

      # A second relabel appending a subclause at path [0] again.
      replacement_two = el("clause", "c1", context: "ClauseContext", children: [
        el("subclause", "s0"), el("subclause", "s1"),
        el("subclause", "s2"), el("subclause", "s_extra"),
        el("note", "n1")
      ])
      edited_twice = el("document", "doc", context: "DocumentContext", children: [
        replacement_two, tree.children[1]
      ])
      full_two = labels_of(profile, edited_twice)
      engine.relabel([0], replacement_two)
      expect(engine.labels_by_element_id).to eq(full_two.labels_by_element_id)
      expect(engine.anchors_by_element_id).to eq(full_two.anchors_by_element_id)
    end

    it "shifts collision suffixes like a fresh label" do
      profile = Kaleidl.load_yaml(<<~YAML)
        schema: mn112/1
        instances:
        - name: ClauseContext
          type: LabelContext
          properties: { name: clause }
        - name: ClauseLabeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: ClauseContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
            anchor: "dup"
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
      YAML
      tree = el("document", "doc", children: %w[c1 c2 c3].map do |id|
        el("clause", id, context: "ClauseContext")
      end)
      # Replace the whole document (path []) with a leading extra clause:
      # the extra "dup" shifts every later suffix by one, including the
      # unchanged c1..c3.
      edited = el("document", "doc", children: [
        el("clause", "c0", context: "ClauseContext"),
        *%w[c1 c2 c3].map { |id| el("clause", id, context: "ClauseContext") }
      ])
      full = labels_of(profile, edited)

      engine = labels_of(profile, tree)
      engine.relabel([], edited)

      expect(full.anchors_by_element_id).to eq(
        "c0" => "dup", "c1" => "dup-2", "c2" => "dup-3", "c3" => "dup-4"
      )
      expect(engine.anchors_by_element_id).to eq(full.anchors_by_element_id)
      expect(engine.labels_by_element_id).to eq(full.labels_by_element_id)
      expect(engine.labels_by_element_id["c1"].anchor).to eq("dup-2")
    end

    it "recomputes target-derived anchors like a fresh label" do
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
            anchor: "clause-%h"
        - name: RefLabeller
          type: Labeller
          properties:
            id: ref_labeller
            context: {ref: DocContext}
            type: ref
            template: [ref: RefTemplate]
            anchor: "ref-%target_h-%target-self-%self"
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
        - name: ClauseGlobalTemplate
          type: LabelTemplate
          properties: { pattern: "Clause %n" }
        - name: RefTemplate
          type: LabelTemplate
          properties: { pattern: "%target" }
      YAML
      tree = el("document", "doc", context: "DocContext", children: [
        el("clause", "c1"), el("clause", "c2"),
        el("ref", "r1", target: "c1")
      ])
      # Prepend a clause: c1 and c2 shift, and r1's target-derived local
      # label and anchor move with them.
      edited = el("document", "doc", context: "DocContext", children: [
        el("clause", "c0"), el("clause", "c1"), el("clause", "c2"),
        el("ref", "r1", target: "c1")
      ])
      full = labels_of(profile, edited)
      expect(full.labels_by_element_id["r1"].anchor).to eq("ref-2-Clause 2-self-Clause 2")

      engine = labels_of(profile, tree)
      engine.relabel([], edited)
      expect(engine.labels_by_element_id).to eq(full.labels_by_element_id)
      expect(engine.anchors_by_element_id).to eq(full.anchors_by_element_id)

      # Retarget r1 (path [3] in the edited tree) at c2: its label and
      # anchor re-resolve to c2's label.
      retargeted = el("ref", "r1", target: "c2")
      edited_twice = el("document", "doc", context: "DocContext", children: [
        el("clause", "c0"), el("clause", "c1"), el("clause", "c2"),
        retargeted
      ])
      full_two = labels_of(profile, edited_twice)
      expect(full_two.labels_by_element_id["r1"].anchor).to eq("ref-3-Clause 3-self-Clause 3")

      engine.relabel([3], retargeted)
      expect(engine.labels_by_element_id).to eq(full_two.labels_by_element_id)
      expect(engine.anchors_by_element_id).to eq(full_two.anchors_by_element_id)
    end
  end
end
