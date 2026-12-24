# frozen_string_literal: true

require "spec_helper"

# The Ractor conformance contract (kaleidl/kaleidl-ruby#70): the public
# API runs inside a fresh Ractor with no setup or publish step, and no
# Context state leaks between Ractors.
RSpec.describe "Ractor conformance" do
  let(:lml_source) { File.read(File.join(VECTORS, "profiles", "iso_iec_label_style.lml")).freeze }
  let(:golden_path) { File.join(VECTORS, "documents", "golden-tree.json").freeze }
  let(:golden_root) { Ractor.make_shareable(JSON.parse(File.read(golden_path))["root"]) }

  def ractor_value(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  before do
    skip "Ractor is not available on this Ruby" unless defined?(Ractor)
  end

  after { Kaleidl.context.clear }

  it "runs the public API inside a fresh Ractor with no setup" do
    result = ractor_value(Ractor.new(lml_source, golden_root) do |source, root|
      ctx = Kaleidl.context
      ctx.register_sequence(
        "RactorConformanceSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "roman_upper" } },
      )
      profile = Kaleidl.load_lml(source)
      labels = Kaleidl::Engine.new(profile).label(root).labels_by_element_id
      Ractor.make_shareable([
        ctx.class.name.dup,
        profile.instances.size,
        labels.size,
        ctx.sequence_value("RactorConformanceSequence", 3),
        Kaleidl.sequence_value("DecimalNumericSequence", 4),
        Kaleidl::ContentElement.new(id: "x", type: "clause").type.dup,
        Kaleidl.version.dup,
      ])
    end)

    expect(result[0]).to eq("Kaleidl::Context")
    expect(result[1]).to be_positive
    expect(result[2]).to be_positive
    expect(result[3]).to eq("III")
    expect(result[4]).to eq("4")
    expect(result[5]).to eq("clause")
    expect(result[6]).to eq(Kaleidl.version)
  end

  it "builds a complete Context inside a Ractor" do
    result = ractor_value(Ractor.new(lml_source, golden_root) do |source, root|
      ctx = Kaleidl::Context.new
      ctx.register_sequence(
        "WorkerContextSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "alpha_lower" } },
      )
      labels = ctx.engine(ctx.load_lml(source)).label(root)
        .labels_by_element_id
      Ractor.make_shareable([labels.size,
                             ctx.sequence_value("WorkerContextSequence", 2)])
    end)

    expect(result[0]).to be_positive
    expect(result[1]).to eq("b")
  end

  it "does not leak the main Ractor's default context into a worker" do
    Kaleidl.context.register_sequence(
      "MainOnlySequence",
      { "type" => "NumericSequence",
        "properties" => { "format" => "decimal" } },
    )

    result = ractor_value(Ractor.new do
      Ractor.make_shareable(
        [Kaleidl.lookup_sequence("MainOnlySequence").nil?,
         Kaleidl.context.registered_sequence_names.empty?],
      )
    end)

    expect(result).to eq([true, true])
  end

  it "does not leak a worker's context state back into the main Ractor" do
    ractor_value(Ractor.new do
      Kaleidl.context.register_sequence(
        "WorkerOnlySequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "decimal" } },
      )
      :done
    end)

    expect(Kaleidl.lookup_sequence("WorkerOnlySequence")).to be_nil
    expect(Kaleidl.context.registered_sequence_names).to be_empty
  end

  it "gives the main Ractor one default Context across its fibers and threads" do
    Kaleidl.context.register_sequence(
      "MainFiberSequence",
      { "type" => "NumericSequence",
        "properties" => { "format" => "roman_upper" } },
    )
    main = Kaleidl.context.object_id
    fiber = Fiber.new { Kaleidl.context.object_id }.resume
    thread = Thread.new { Kaleidl.context.object_id }.value
    enumerator = Enumerator.new { |y| y << Kaleidl.context.object_id }.next
    seen = Fiber.new do
      Kaleidl.context.sequence_value("MainFiberSequence", 4)
    end.resume

    expect([fiber, thread, enumerator].uniq).to eq([main])
    expect(seen).to eq("IV")
  end

  it "gives a worker Ractor one default Context across its fibers and threads" do
    result = ractor_value(Ractor.new do
      ctx = Kaleidl.context
      ctx.register_sequence(
        "WorkerFiberSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "alpha_lower" } },
      )
      fiber = Fiber.new { Kaleidl.context.object_id }.resume
      thread = Thread.new { Kaleidl.context.object_id }.value
      enumerator = Enumerator.new { |y| y << Kaleidl.context.object_id }.next
      seen = Fiber.new { Kaleidl.lookup_sequence("WorkerFiberSequence") }.resume
      [fiber == ctx.object_id, thread == ctx.object_id, enumerator == ctx.object_id,
       seen["properties"]["format"]]
    end)

    expect(result).to eq([true, true, true, "alpha_lower"])
  end

  it "accepts a shareable Context across a Ractor boundary" do
    shared = Ractor.make_shareable(
      Kaleidl::Context.new.register_sequence(
        "SharedSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "roman_upper" } },
      ),
    )

    result = ractor_value(Ractor.new(shared) do |ctx|
      frozen = begin
        ctx.register_sequence("NopeSequence", { "type" => "NumericSequence" })
        :mutable
      rescue FrozenError
        :frozen
      end
      Ractor.make_shareable(
        [ctx.sequence_value("SharedSequence", 4),
         ctx.lookup_sequence("SharedSequence")["type"].dup, frozen],
      )
    end)

    expect(result).to eq(["IV", "NumericSequence", :frozen])
  end

  it "keeps the module's constants shareable read-only content" do
    constants = [Kaleidl::VERSION, Kaleidl::RactorSupport, Kaleidl::Context,
                 Kaleidl::ContentElement, Kaleidl::Instance, Kaleidl::Profile,
                 Kaleidl::Label, Kaleidl::Engine]

    expect(constants).to all(satisfy { |value| Ractor.shareable?(value) })
  end

  describe "the worker surface and shareable results" do
    let(:profile) { Kaleidl.load_lml(lml_source) }

    def expected_labels
      Kaleidl::Engine.new(profile).label(golden_root).labels_by_element_id
    end

    it "hands a loaded profile to a worker with no make_shareable step" do
      labels = ractor_value(Ractor.new(profile, golden_root) do |p, root|
        Kaleidl::Engine.new(p).label(root).labels_by_element_id
      end)

      expect(labels).to eq(expected_labels)
    end

    it "returns a worker's labels with no make_shareable step" do
      labels = ractor_value(Ractor.new(lml_source, golden_root) do |source, root|
        Kaleidl::Engine.new(Kaleidl.load_lml(source)).label(root).labels_by_element_id
      end)

      expect(labels).to eq(expected_labels)
      expect(Ractor.shareable?(labels)).to be(true)
    end

    it "runs to_lml, the profile lookups and the typed errors inside a worker" do
      result = ractor_value(Ractor.new(lml_source) do |source|
        loaded = Kaleidl.load_lml(source)
        errors = []
        begin
          Kaleidl.load_yaml("nope")
        rescue Kaleidl::ParseError
          errors << :parse
        end
        begin
          Kaleidl.sequence_value("NoSuchSequence", 1)
        rescue Kaleidl::ResolutionError
          errors << :resolution
        end
        [loaded.to_lml.size, loaded.style.name, loaded.labeller_names.size,
         loaded.labeller_by_id("clause_labeller").name, loaded.context_names.size, errors]
      end)

      expect(result[0]).to be_positive
      expect(result[1]).to eq("ISOIECLabelStyle")
      expect(result[2]).to eq(31)
      expect(result[3]).to eq("ClauseLabeller")
      expect(result[4]).to eq(11)
      expect(result[5]).to eq(%i[parse resolution])
    end

    it "labels a shareable ContentElement tree in a worker" do
      doc = Kaleidl::ContentElement.new(id: "doc", type: "document",
                                        context: "DocumentContext")
      doc.add_child(Kaleidl::ContentElement.new(id: "c1", type: "clause",
                                                context: "ClauseContext"))

      value = ractor_value(Ractor.new(profile, Ractor.make_shareable(doc)) do |p, tree|
        Kaleidl::Engine.new(p).label(tree).labels_by_element_id["c1"].value
      end)

      expect(value).to eq("1")
    end

    it "builds an engine through a shareable Context in a worker" do
      shared = Ractor.make_shareable(
        Kaleidl::Context.new.register_sequence(
          "SharedWorkerSequence",
          { "type" => "NumericSequence",
            "properties" => { "format" => "roman_upper" } },
        ),
      )

      result = ractor_value(Ractor.new(shared, profile, golden_root, expected_labels) do |ctx, p, root, want|
        labels = ctx.engine(p).label(root).labels_by_element_id
        [labels == want, ctx.sequence_value("SharedWorkerSequence", 4),
         ctx.engine(p).context.equal?(ctx)]
      end)

      expect(result).to eq([true, "IV", true])
    end

    it "runs a nested Ractor" do
      value = ractor_value(Ractor.new do
        inner = Ractor.new { Kaleidl.sequence_value("DecimalNumericSequence", 2) }
        inner.respond_to?(:value) ? inner.value : inner.take
      end)

      expect(value).to eq("2")
    end

    it "runs parallel workers to the same shareable result" do
      runs = Array.new(4) do
        Ractor.new(profile, golden_root) do |p, root|
          Kaleidl::Engine.new(p).label(root).labels_by_element_id
        end
      end.map { |ractor| ractor_value(ractor) }

      expect(runs.uniq.size).to eq(1)
      expect(runs.first).to eq(expected_labels)
    end

    it "keeps every result Ractor-shareable read-only content" do
      Kaleidl.context.register_sequence(
        "ShareableSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "roman_upper" } },
      )
      labels = expected_labels

      results = [profile, profile.instances.first, profile.to_lml, labels,
                 labels.values.first, Kaleidl.lookup_sequence("DecimalNumericSequence"),
                 Kaleidl.lookup_sequence("ShareableSequence"),
                 Kaleidl.sequence_value("DecimalNumericSequence", 3), Kaleidl.version]

      expect(results).to all(satisfy { |value| Ractor.shareable?(value) })
    end
  end
end
