# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Kaleidl::Context" do
  let(:lml_source) { File.read(File.join(VECTORS, "profiles", "iso_iec_label_style.lml")).freeze }
  let(:yaml_source) { File.read(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml")).freeze }
  let(:profile_path) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml").freeze }
  let(:golden_path) { File.join(VECTORS, "documents", "golden-tree.json").freeze }
  let(:golden_root) { JSON.parse(File.read(golden_path))["root"] }

  after { Kaleidl.context.clear }

  it "keeps a default Context per Ractor, created on first use" do
    expect(Kaleidl.context).to be_a(Kaleidl::Context)
    expect(Kaleidl.context).to equal(Kaleidl.context)
  end

  it "is complete on its own" do
    context = Kaleidl::Context.new

    expect(context.load_lml(lml_source).instances.size).to be_positive
    expect(context.load_yaml(yaml_source).instances.size).to be_positive
    expect(context.load_profile(profile_path).instances.size).to be_positive
    expect(context.lookup_sequence("DecimalNumericSequence"))
      .to include("type" => "NumericSequence")
    expect(context.sequence_value("DecimalNumericSequence", 3)).to eq("3")
    expect(context.version).to eq(Kaleidl.version)

    profile = context.load_lml(lml_source)
    expect(context.profile_to_lml(profile))
      .to include("instance ISOIECLabelStyle < LabelStyle")
    labels = context.engine(profile).label(golden_root).labels_by_element_id
    expect(labels).not_to be_empty
  end

  it "registers a sequence spec, layered over the builtin declarations" do
    context = Kaleidl::Context.new
    spec = {
      "type" => "NumericSequence",
      "properties" => { "format" => "roman_upper" },
    }

    expect(context.register_sequence("CustomSequence", spec)).to equal(context)
    expect(context.registered_sequence_names).to eq(["CustomSequence"])
    expect(context.lookup_sequence("CustomSequence"))
      .to eq("type" => "NumericSequence",
             "properties" => { "format" => "roman_upper" })
    expect(context.sequence_value("CustomSequence", 3)).to eq("III")
    expect(context.sequence_value("DecimalNumericSequence", 3)).to eq("3")
  end

  it "stores a frozen copy of the registered spec" do
    context = Kaleidl::Context.new
    spec = { "type" => "NumericSequence",
             "properties" => { "format" => "decimal" } }

    context.register_sequence("FrozenSequence", spec)
    spec["properties"]["format"] = "roman_upper"

    registered = context.lookup_sequence("FrozenSequence")
    expect(registered).to be_frozen
    expect(registered["properties"]).to be_frozen
    expect(registered.dig("properties", "format")).to eq("decimal")
    expect(context.sequence_value("FrozenSequence", 3)).to eq("3")
  end

  it "returns frozen, Ractor-shareable values from every operation" do
    skip "Ractor is not available on this Ruby" unless defined?(Ractor)
    context = Kaleidl::Context.new
    profile = context.load_lml(lml_source)
    builtin = context.lookup_sequence("DecimalNumericSequence")
    value = context.sequence_value("DecimalNumericSequence", 3)
    document = context.profile_to_lml(profile)
    version = context.version

    expect(builtin).to be_frozen
    expect(builtin["properties"]).to be_frozen
    expect(builtin["name"]).to be_frozen
    expect(value).to be_frozen
    expect(document).to be_frozen
    expect(version).to be_frozen
    expect([builtin, value, document, version])
      .to all(satisfy { |result| Ractor.shareable?(result) })
    expect(context.lookup_sequence("NoSuchSequence")).to be_nil
  end

  it "prefers a registered spec over the builtin declaration" do
    context = Kaleidl::Context.new
    context.register_sequence(
      "DecimalNumericSequence",
      { "type" => "NumericSequence",
        "properties" => { "format" => "roman_upper" } },
    )

    expect(context.sequence_value("DecimalNumericSequence", 3)).to eq("III")
    expect(Kaleidl::Context.new.sequence_value("DecimalNumericSequence", 3))
      .to eq("3")
  end

  it "prefers an explicit lookup map over the registered specs" do
    context = Kaleidl::Context.new
    context.register_sequence(
      "DecimalNumericSequence",
      { "type" => "NumericSequence",
        "properties" => { "format" => "roman_upper" } },
    )
    explicit = {
      "DecimalNumericSequence" => {
        "type" => "NumericSequence",
        "properties" => { "format" => "decimal" },
      },
    }

    expect(context.sequence_value("DecimalNumericSequence", 3, explicit))
      .to eq("3")
  end

  it "keeps contexts independent" do
    first = Kaleidl::Context.new
    second = Kaleidl::Context.new
    first.register_sequence(
      "OnlyFirstSequence",
      { "type" => "NumericSequence",
        "properties" => { "format" => "decimal" } },
    )

    expect(first.lookup_sequence("OnlyFirstSequence")).not_to be_nil
    expect(second.lookup_sequence("OnlyFirstSequence")).to be_nil
    expect(second.registered_sequence_names).to be_empty
  end

  it "clears the registered specs" do
    context = Kaleidl::Context.new
    context.register_sequence(
      "ClearableSequence",
      { "type" => "NumericSequence",
        "properties" => { "format" => "decimal" } },
    )

    expect(context.clear).to equal(context)
    expect(context.registered_sequence_names).to be_empty
    expect(context.lookup_sequence("ClearableSequence")).to be_nil
    expect(context.sequence_value("DecimalNumericSequence", 3)).to eq("3")
  end

  describe "the module-level facade" do
    it "delegates to the default Context" do
      Kaleidl.context.register_sequence(
        "FacadeSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "roman_upper" } },
      )

      expect(Kaleidl.lookup_sequence("FacadeSequence"))
        .to include("type" => "NumericSequence")
      expect(Kaleidl.sequence_value("FacadeSequence", 4)).to eq("IV")
    end

    it "accepts an explicit context:" do
      context = Kaleidl::Context.new
      context.register_sequence(
        "ExplicitSequence",
        { "type" => "NumericSequence",
          "properties" => { "format" => "roman_upper" } },
      )

      expect(Kaleidl.lookup_sequence("ExplicitSequence", context: context))
        .to include("type" => "NumericSequence")
      expect(Kaleidl.sequence_value("ExplicitSequence", 4, nil,
                                    context: context)).to eq("IV")
      expect(Kaleidl.load_lml(lml_source, context: context).instances)
        .not_to be_empty
      expect(Kaleidl.load_yaml(yaml_source, context: context).instances)
        .not_to be_empty
      expect(Kaleidl.load_profile(profile_path, context: context).instances)
        .not_to be_empty
      expect(Kaleidl.version(context: context)).to eq(Kaleidl.version)

      # the default Context does not see the explicit one's registry
      expect(Kaleidl.lookup_sequence("ExplicitSequence")).to be_nil
    end

    it "builds engines bound to a context" do
      context = Kaleidl::Context.new
      profile = context.load_lml(lml_source)

      expect(context.engine(profile).context).to equal(context)
      expect(Kaleidl::Engine.new(profile).context).to equal(Kaleidl.context)
      expect(Kaleidl::Engine.new(profile, {}, context: context).context)
        .to equal(context)
    end
  end

  it "resolves the autoload tree at load (Kaleidl.warm!)" do
    %i[
      VERSION RactorSupport Context ContentElement Instance Profile Label Engine
    ].each do |name|
      expect(Kaleidl.autoload?(name)).to be_nil
    end
    expect(Kaleidl.warm!).to equal(Kaleidl)
  end
end
