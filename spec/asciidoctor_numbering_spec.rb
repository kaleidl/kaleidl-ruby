# frozen_string_literal: true

require "spec_helper"
require_relative "../examples/asciidoctor_numbering"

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

      [[list_config]]
      .Configuration items
      . First
      . Second

      NOTE: A note.

      [appendix]
      [[annex_a]]
      == Extra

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
  end

  it "prefixes the section titles with the assignment" do
    titles = labelled_document.find_by(context: :section)
      .select { |section| section.level.positive? }
      .map(&:title)
    expect(titles).to eq(
      ["1 Scope", "1.1 General", "2 Requirements", "Annex A Extra", "A.1 Annex detail"]
    )
  end

  it "runs as an Asciidoctor extension and renders the labels in the HTML" do
    profile_path = profile
    registry = Asciidoctor::Extensions.create do
      treeprocessor KaleidlAsciidoctor::Numbering.new(profile_path)
    end
    html = Asciidoctor.convert(adoc, safe: :safe, extension_registry: registry)
    expect(html).to include("1 Scope</h2>")
    expect(html).to include("1.1 General</h3>")
    expect(html).to include("2 Requirements</h2>")
    expect(html).to include("Annex A Extra</h2>")
    expect(html).to include("A.1 Annex detail</h3>")
  end
end
