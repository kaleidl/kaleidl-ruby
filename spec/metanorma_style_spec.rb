# frozen_string_literal: true

require "spec_helper"
require_relative "../lib/kaleidl/asciidoctor_numbering"

# The Metanorma-style downstream integration example
# (examples/metanorma_style/, kaleidl/kaleidl-ruby#151): the example
# document loaded through the Asciidoctor adapter, so the example cannot
# rot.
RSpec.describe "examples/metanorma_style" do
  let(:example_dir) { File.expand_path("../examples/metanorma_style", __dir__) }
  let(:profile_path) { File.join(example_dir, "profile.yaml") }
  let(:document_path) { File.join(example_dir, "document.adoc") }

  let(:document) do
    doc = Asciidoctor.load_file(document_path, safe: :safe)
    KaleidlAsciidoctor::Numbering.new(profile_path).process(doc)
    doc
  end

  let(:rows) { KaleidlAsciidoctor.rows(document) }
  let(:html) do
    Asciidoctor.convert(File.read(document_path), safe: :safe,
                        extension_registry: KaleidlAsciidoctor.registry(profile_path))
  end

  def row(id)
    rows.find { |_, rid, _, _| rid == id }&.drop(2)
  end

  it "carries the vendored ISO/IEC profile" do
    vendored = File.join(VECTORS, "profiles", "iso_iec_label_style.yaml")
    expect(Kaleidl.load_profile(profile_path)).to eq(Kaleidl.load_profile(vendored))
  end

  it "numbers the clauses and subclauses from the profile" do
    expect(row("scope")).to eq(["1", "Clause 1"])
    expect(row("normative-references")).to eq(["2", "Clause 2"])
    expect(row("terms-and-definitions")).to eq(["3", "Clause 3"])
    expect(row("term-measurement-uncertainty")).to eq(["3.1", "3.1"])
    expect(row("term-calibration")).to eq(["3.2", "3.2"])
    expect(row("principles")).to eq(["4", "Clause 4"])
    expect(row("principles-overview")).to eq(["4.1", "4.1"])
    expect(row("principles-budget")).to eq(["4.2", "4.2"])
  end

  it "leaves the Foreword and Introduction unnumbered, with the Introduction subclause as 0.1" do
    expect(rows.map { |_, id, _, _| id }).not_to include("_foreword", "introduction")
    expect(row("intro-purpose")).to eq(["0.1", "0.1"])
  end

  it "numbers figures, tables, notes, examples and lists by their context" do
    expect(row("fig-workflow")).to eq(["Figure 1", "Figure 1"])
    expect(row("tab-parameters")).to eq(["Table 1", "Table 1"])
    expect(row("list-checks")).to eq(["List 1", "List 1"])
    expect(rows.select { |kind, _, _, _| kind == :admonition }.map { |_, _, a, r| [a, r] })
      .to eq([
        ["NOTE 1", "Clause 4, NOTE 1"],
        ["NOTE 2", "Clause 4, NOTE 2"],
        ["NOTE", "4.1, NOTE"],
        ["NOTE", "Clause A.1, NOTE"],
      ])
    expect(rows.select { |kind, _, _, _| kind == :example }.map { |_, _, a, r| [a, r] })
      .to eq([["EXAMPLE", "Clause 4, EXAMPLE"]])
    expect(rows.select { |kind, _, _, _| kind == :list_item }.map { |_, _, a, _| a })
      .to eq(["—", "—", "a)", "b)", "[1]", "[2]"])
  end

  it "numbers the annex and its clauses like the annex vocabulary" do
    expect(row("annex-a")).to eq(["Annex A", "Annex A"])
    expect(row("annex-a-budget")).to eq(["A.1", "Clause A.1"])
    expect(row("annex-a-reporting")).to eq(["A.2", "Clause A.2"])
    expect(row("fig-annex-budget")).to eq(["Figure A.1", "Figure A.1"])
  end

  it "leaves the bibliography unnumbered and numbers its entries [n]" do
    expect(rows.map { |_, id, _, _| id }).not_to include("_bibliography")
    expect(rows.select { |_, _, a, _| a.start_with?("[") }.map { |_, _, a, r| [a, r] })
      .to eq([["[1]", "[1]"], ["[2]", "[2]"]])
  end

  it "prefixes the section titles with the assignment" do
    titles = document.find_by(context: :section)
      .select { |section| section.level.positive? }
      .map(&:title)
    expect(titles).to eq([
      "Foreword", "Introduction", "0.1 Purpose of this document",
      "1 Scope", "2 Normative references", "3 Terms and definitions",
      "3.1 Measurement uncertainty", "3.2 Calibration", "4 Principles",
      "4.1 Overview", "4.2 Uncertainty budget",
      "Annex A Example of an uncertainty budget",
      "A.1 Budget for a 10 kg weight", "A.2 Reporting the result",
      "Bibliography",
    ])
  end

  it "replaces the figure and table captions with the profile's assignments" do
    expect(html).to include("Figure 1. Measurement uncertainty workflow")
    expect(html).to include("Table 1. Sources of measurement uncertainty")
    expect(html).to include("Figure A.1. Uncertainty contributions for a 10 kg weight")
    expect(html).not_to include("Figure 2.")
    expect(html).not_to include("Table 2.")
  end

  it "renders the xrefs with the target's reference label" do
    expect(html).to include('<a href="#scope">Clause 1</a>')
    expect(html).to include('<a href="#terms-and-definitions">Clause 3</a>')
    expect(html).to include('<a href="#principles">Clause 4</a>')
    expect(html).to include('<a href="#principles-overview">4.1</a>')
    expect(html).to include('<a href="#fig-workflow">Figure 1</a>')
    expect(html).to include('<a href="#tab-parameters">Table 1</a>')
    expect(html).to include('<a href="#annex-a">Annex A</a>')
    expect(html).to include('<a href="#annex-a-budget">Clause A.1</a>')
    expect(html).to include('<a href="#intro-purpose">0.1</a>')
  end
end
