# frozen_string_literal: true

require "spec_helper"
require_relative "../lib/kaleidl/asciidoctor_numbering"

# The Asciidoctor numbering prototype (kaleidl/kaleidl-ruby#108): an
# Asciidoctor document labelled by an MN 112 profile — the same
# assignment/reference forms the testsuite vectors assert.
RSpec.describe KaleidlAsciidoctor::Numbering do
  let(:profile) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml") }
  let(:adoc) do
    <<~ADOC
      = Specification
      :sectnums!:

      [[scope]]
      == Scope

      === General

      [[fig_arch]]
      .Architecture
      image::arch.png[alt=Architecture]

      [[tab_params]]
      .Parameters
      |===
      | a | b
      |===

      [[requirements]]
      == Requirements

      See <<scope>>, <<tab_params>> and <<annex_a>>.

      [[list_config]]
      .Configuration items
      . First
      . Second

      NOTE: A note.

      [appendix]
      [[annex_a]]
      == Extra

      [[fig_a1]]
      .Annex figure
      image::anx.png[alt=Annex figure]

      [[annex_a_intro]]
      === Annex detail
    ADOC
  end

  def labelled_document
    document = Asciidoctor.load(adoc, safe: :safe)
    described_class.new(profile).process(document)
    document
  end

  def rows
    KaleidlAsciidoctor.rows(labelled_document)
  end

  def row(id)
    rows.find { |_, rid, _, _| rid == id }&.drop(2)
  end

  it "labels clauses and subclauses like the golden-tree vector" do
    expect(row("scope")).to eq(["1", "Clause 1"])
    expect(row("_general")).to eq(["1.1", "1.1"])
    expect(row("requirements")).to eq(["2", "Clause 2"])
  end

  it "labels figures, tables, lists, list items and notes" do
    expect(row("fig_arch")).to eq(["Figure 1", "Figure 1"])
    expect(row("tab_params")).to eq(["Table 1", "Table 1"])
    expect(row("list_config")).to eq(["List 1", "List 1"])
    expect(rows.select { |kind, _, _, _| kind == :list_item }.map { |_, _, a, _| a })
      .to eq(["a)", "b)"])
    expect(rows.find { |_, _, _, reference| reference.end_with?(", NOTE") }.drop(2))
      .to eq(["NOTE", "Clause 2, NOTE"])
  end

  it "labels an appendix as an annex and its sections as annex clauses" do
    expect(row("annex_a")).to eq(["Annex A", "Annex A"])
    expect(row("annex_a_intro")).to eq(["A.1", "Clause A.1"])
    expect(row("fig_a1")).to eq(["Figure A.1", "Figure A.1"])
  end

  it "prefixes the section titles with the assignment" do
    titles = labelled_document.find_by(context: :section)
      .select { |section| section.level.positive? }
      .map(&:title)
    expect(titles).to eq(
      ["1 Scope", "1.1 General", "2 Requirements", "Annex A Extra", "A.1 Annex detail"]
    )
  end

  it "replaces the block caption with the profile's assignment" do
    html = Asciidoctor.convert(adoc, safe: :safe, extension_registry: KaleidlAsciidoctor.registry(profile))
    expect(html).to include("Figure A.1. Annex figure")
    expect(html).not_to include("Figure 2.")
    expect(html).to include("Table 1. Parameters")
  end

  it "renders xrefs with the target's reference label" do
    html = Asciidoctor.convert(adoc, safe: :safe, extension_registry: KaleidlAsciidoctor.registry(profile))
    expect(html).to include('<a href="#scope">Clause 1</a>')
    expect(html).to include('<a href="#tab_params">Table 1</a>')
    expect(html).to include('<a href="#annex_a">Annex A</a>')
  end

  it "keeps nested markup in an unlabelled xref and labels a labelled one" do
    source = <<~ADOC
      = Specification
      :sectnums!:

      [[scope]]
      == Scope

      See <<foreign,the *bold* clause>> and <<scope>>.
    ADOC
    html = Asciidoctor.convert(source, safe: :safe, extension_registry: KaleidlAsciidoctor.registry(profile))
    expect(html).to include('<a href="#foreign">the <strong>bold</strong> clause</a>')
    expect(html).to include('<a href="#scope">Clause 1</a>')
  end

  it "runs as an Asciidoctor extension and renders the labels in the HTML" do
    html = Asciidoctor.convert(adoc, safe: :safe, extension_registry: KaleidlAsciidoctor.registry(profile))
    expect(html).to include("1 Scope</h2>")
    expect(html).to include("1.1 General</h3>")
    expect(html).to include("2 Requirements</h2>")
    expect(html).to include("Annex A Extra</h2>")
    expect(html).to include("A.1 Annex detail</h3>")
  end

  describe "Metanorma-style front and back matter" do
    let(:adoc) do
      <<~ADOC
        = Standard
        :sectnums!:

        [preface]
        == Foreword

        Text.

        [preface]
        == Introduction

        [[intro_scope]]
        === Purpose

        [[scope]]
        == Scope

        [[general]]
        === General

        NOTE: A note in a subclause.

        [bibliography]
        == Bibliography

        * First reference
        * Second reference
      ADOC
    end

    it "leaves preface sections unnumbered and numbers an Introduction's subclauses 0.1" do
      expect(rows.map { |_, id, _, _| id }).not_to include("_foreword", "_introduction")
      expect(row("intro_scope")).to eq(["0.1", "0.1"])
      expect(row("scope")).to eq(["1", "Clause 1"])
      expect(row("general")).to eq(["1.1", "1.1"])
    end

    it "restarts notes in a subclause through SubclauseContext" do
      note = rows.find { |_, _, assignment, _| assignment.start_with?("NOTE") }
      expect(note.drop(2)).to eq(["NOTE", "1.1, NOTE"])
    end

    it "leaves the bibliography unnumbered and numbers its entries [n]" do
      expect(rows.map { |_, id, _, _| id }).not_to include("_bibliography")
      expect(rows.select { |_, _, assignment, _| assignment.start_with?("[") }
        .map { |_, _, assignment, reference| [assignment, reference] })
        .to eq([["[1]", "[1]"], ["[2]", "[2]"]])
    end
  end

  describe "the kaleidl-profile document attribute" do
    around do |example|
      KaleidlAsciidoctor.register!
      example.run
    ensure
      Asciidoctor::Extensions.unregister(:kaleidl_profile)
    end

    it "numbers a document that names the profile with the attribute" do
      source = <<~ADOC
        :kaleidl-profile: #{profile}
        :sectnums!:

        [[scope]]
        == Scope

        [[general]]
        === General

        [[fig_arch]]
        .Architecture
        image::arch.png[alt=Architecture]
      ADOC
      html = Asciidoctor.convert(source, safe: :safe)
      expect(html).to include("1 Scope</h2>")
      expect(html).to include("1.1 General</h3>")
      expect(html).to include("Figure 1. Architecture")
    end

    it "leaves a document without the attribute to Asciidoctor's own numbering" do
      html = Asciidoctor.convert("== Scope\n", safe: :safe)
      expect(html).to include("Scope</h2>")
      expect(html).not_to include("1 Scope")
    end
  end

  # The xref postprocessor's anchor rewrite (kaleidl/kaleidl-ruby#181).
  describe KaleidlAsciidoctor::XrefLabels do
    let(:labels) { { "scope" => "Clause 1", "annex_a" => "Annex A" } }
    let(:numbering) { Struct.new(:reference_labels).new(labels) }
    subject(:postprocessor) { described_class.new(numbering) }

    def xrefs(html)
      postprocessor.process(nil, html)
    end

    it "replaces a labelled target's text with its reference label" do
      expect(xrefs('<p>See <a href="#scope">Scope</a>.</p>'))
        .to eq('<p>See <a href="#scope">Clause 1</a>.</p>')
    end

    it "replaces nested markup inside a labelled target" do
      expect(xrefs('<a href="#scope">the <strong>bold</strong> clause</a>'))
        .to eq('<a href="#scope">Clause 1</a>')
    end

    it "keeps an unlabelled target's inner text and nested markup" do
      html = '<a href="#foreign">the <strong>bold</strong> clause</a>'
      expect(xrefs(html)).to eq(html)
    end

    it "ends the link at the first closing tag and keeps the following text" do
      expect(xrefs('<a href="#scope">x</a> and <a href="#annex_a">y</a>'))
        .to eq('<a href="#scope">Clause 1</a> and <a href="#annex_a">Annex A</a>')
    end

    it "keeps a multiline anchor body" do
      html = "<a href=\"#foreign\">line 1\nline 2</a>"
      expect(xrefs(html)).to eq(html)
    end

    it "swallows a nested opening tag up to the first closing tag" do
      html = '<a href="#scope">unclosed <a href="#annex_a">Annex</a>'
      expect(xrefs(html)).to eq('<a href="#scope">Clause 1</a>')
    end

    it "leaves malformed and unclosed anchors untouched" do
      html = '<a href="#">empty</a> <a href="#scope" class="x">nope</a> <a href="#scope">unclosed'
      expect(xrefs(html)).to eq(html)
    end

    it "stays linear on thousands of unclosed anchors" do
      hostile = '<a href="#!">a' * 50_000
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = xrefs(hostile)
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      expect(result).to eq(hostile)
      expect(elapsed).to be < 2.0
    end
  end
end
