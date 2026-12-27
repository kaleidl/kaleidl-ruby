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

    it "aliases Label#reference as #global_value" do
      label = Kaleidl::Engine.new(profile)
        .label(golden_doc["root"]).labels_by_element_id.values.first
      expect(label.global_value).to eq(label.reference)
    end

    it "returns a frozen, Ractor-shareable result" do
      skip "Ractor is not available on this Ruby" unless defined?(Ractor)
      labels = Kaleidl::Engine.new(profile).label(golden_doc["root"]).labels_by_element_id
      label = labels.values.first

      expect(labels).to be_frozen
      expect(label).to be_frozen
      expect(label.value).to be_frozen
      expect(label.reference).to be_frozen
      expect(labels.values).to all(satisfy { |entry| Ractor.shareable?(entry) })
      expect(Ractor.shareable?(labels)).to be(true)
      expect { label.value = "changed" }.to raise_error(FrozenError)
      expect { labels.delete(labels.keys.first) }.to raise_error(FrozenError)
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

    # Mirrors the core's tests/explicit_number.rs: an explicit number is
    # used verbatim as the sequence value, chains into the descendants'
    # hierarchical labels, and an all-digit number moves the counter.
    describe "explicit numbers" do
      let(:clause) { ->(id, extra = {}) { { "id" => id, "type" => "clause", "context" => "ClauseContext" }.merge(extra) } }

      def doc(*children)
        { "id" => "doc", "type" => "document", "context" => "DocumentContext", "children" => children }
      end

      def labels_for(tree)
        Kaleidl::Engine.new(profile).label(tree).labels_by_element_id
      end

      it "uses an explicit number verbatim without taking a counter position" do
        tree = doc(clause.("c3"), clause.("c3bis", "number" => "3bis"), clause.("c4"))

        labels = labels_for(tree)

        expect(%w[c3 c3bis c4].map { |id| labels[id].sequence_value }).to eq(%w[1 3bis 2])
        expect(labels["c3bis"].position).to be_nil
        expect(labels["c3"].position).to eq(1)
        expect(labels["c4"].position).to eq(2)
      end

      it "chains an explicit number into the descendants' hierarchical labels" do
        bis = clause.("c3bis", "number" => "3bis").merge(
          "children" => [{ "id" => "c3bis_1", "type" => "subclause", "context" => "ClauseContext" }]
        )
        tree = doc(bis)

        labels = labels_for(tree)

        expect(labels["c3bis_1"].hierarchical).to eq("3bis.1")
        expect(labels["c3bis_1"].sequence_value).to eq("1")
      end

      it "lets an all-digit number move the counter (0 then 1; 10 then 11)" do
        tree = doc(clause.("c0", "number" => "0"), clause.("c1"),
                   clause.("c10", "number" => "10"), clause.("c11"))

        labels = labels_for(tree)

        expect(%w[c0 c1 c10 c11].map { |id| labels[id].sequence_value }).to eq(%w[0 1 10 11])
        expect(labels["c0"].position).to be_nil
        expect(labels["c10"].position).to be_nil
        expect(labels["c1"].position).to eq(1)
        expect(labels["c11"].position).to eq(11)
      end

      it "treats a null number like a missing one" do
        tree = doc(clause.("c1", "number" => nil), clause.("c2"))

        labels = labels_for(tree)

        expect(%w[c1 c2].map { |id| labels[id].sequence_value }).to eq(%w[1 2])
        expect(labels["c1"].position).to eq(1)
        expect(labels["c2"].position).to eq(2)
      end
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

# Incremental relabel (kaleidl/kaleidl-rs#91): `Engine#relabel(path,
# subtree)` equals a full `label` of the edited tree, label for label,
# for every subtree of the vector documents — and chains.
RSpec.describe Kaleidl::Engine, "#relabel" do
  RELABEL_SETS = [
    ["iso_iec_label_style.yaml", "golden-tree.json", nil],
    ["iso_iec_label_style.yaml", "multi-annex-tree.json", nil],
    ["iso_iec_label_style.yaml", "explicit-number-tree.json", nil],
    ["parent_separator_label_style.yaml", "parent-separator-tree.json", nil],
    ["jis_2019_label_style.yaml", "jis-tree.json", nil]
  ].freeze

  def all_paths(node, prefix = [], out = [])
    out << prefix
    node.fetch("children", []).each_with_index do |child, index|
      all_paths(child, prefix + [index], out)
    end
    out
  end

  def node_at(node, path)
    path.reduce(node) { |current, index| current.fetch("children")[index] }
  end

  def replace_at(node, path, replacement)
    return replacement if path.empty?

    head = path[0...-1]
    parent = head.reduce(node) { |current, index| current.fetch("children")[index] }
    parent.fetch("children")[path[-1]] = replacement
    node
  end

  # The three edits a subtree gets: a child appended, the last child
  # removed, and the subtree replaced unchanged.
  def mutate(node, kind)
    copy = Marshal.load(Marshal.dump(node))
    case kind
    when 0
      template = copy.fetch("children", [nil]).first ||
                 { "type" => "clause", "id" => "new-clause", "context" => "ClauseContext" }
      added = Marshal.load(Marshal.dump(template))
      added["id"] = "#{template['id'] || 'node'}--added"
      added["children"] = []
      copy["children"] = copy.fetch("children", []) + [added]
    when 1
      copy.fetch("children", []).pop
    end
    copy
  end

  def labels_of(profile, labels, root)
    Kaleidl::Engine.new(profile, labels || {}).label(root).labels_by_element_id
  end

  RELABEL_SETS.each do |(profile_name, document_name, labels_name)|
    it "relabels #{document_name} to the full labeling of the edited tree" do
      profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", profile_name))
      labels = labels_name &&
               JSON.parse(File.read(File.join(VECTORS, "documents", labels_name)))
      root = JSON.parse(File.read(File.join(VECTORS, "documents", document_name)))["root"]
      all_paths(root).each do |path|
        (0..2).each do |kind|
          replaced = mutate(node_at(root, path), kind)
          edited = replace_at(Marshal.load(Marshal.dump(root)), path,
                              Marshal.load(Marshal.dump(replaced)))
          want = labels_of(profile, labels, edited)

          engine = Kaleidl::Engine.new(profile, labels || {}).label(root)
          expect(engine.relabel(path, replaced)).to be(engine)
          expect(engine.labels_by_element_id).to eq(want)
          expect(engine.labels_by_element_id).to be_frozen

          next if kind == 2

          # Chained: a second relabel on the same engine stays equal too.
          twice = mutate(node_at(edited, path), kind == 0 ? 1 : 0)
          edited_twice = replace_at(Marshal.load(Marshal.dump(edited)), path,
                                    Marshal.load(Marshal.dump(twice)))
          engine.relabel(path, twice)
          expect(engine.labels_by_element_id)
            .to eq(labels_of(profile, labels, edited_twice))
        end
      end
    end
  end

  it "refuses a relabel before a label" do
    profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml"))
    root = JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"]
    expect { Kaleidl::Engine.new(profile).relabel([0], root) }
      .to raise_error(Kaleidl::Error, /relabel requires a completed label/)
  end

  it "refuses a path the labeled tree does not have" do
    profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml"))
    root = JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"]
    engine = Kaleidl::Engine.new(profile).label(root)
    expect { engine.relabel([99], root) }
      .to raise_error(Kaleidl::Error, /not in the labeled tree/)
  end

  it "takes the path as an Array of child indices" do
    profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml"))
    root = JSON.parse(File.read(File.join(VECTORS, "documents", "golden-tree.json")))["root"]
    engine = Kaleidl::Engine.new(profile).label(root)
    expect { engine.relabel("0", root) }
      .to raise_error(Kaleidl::Error, /Array of child indices/)
  end
end
