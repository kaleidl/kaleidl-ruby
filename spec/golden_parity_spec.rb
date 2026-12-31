# frozen_string_literal: true

require "spec_helper"

# Golden-tree parity: over every expected labels map in the vendored
# testsuite the engine must reproduce the map byte-exact over
# {assignment, reference} — the same parameterized loop the other
# runtimes drive (kaleidl-py tests/test_golden.py,
# kaleidl-rs tests/golden_parity.rs).
#
# The vector set is discovered from vectors/expected/**/*-labels*.json
# and each map is resolved to its profile, document and catalog by the
# same rules the conformance kit uses (kaleidl-testsuite
# tools/conformance.py: the registered vectors, then
# _heuristic_metadata).
module GoldenParity
  EXPECTED_DIR = File.join(VECTORS, "expected").freeze

  # One expected labels map and its inputs, each a path relative to the
  # vectors directory.
  Vector = Struct.new(:profile, :document, :catalog, :expected, keyword_init: true) do
    def document_name
      File.basename(document)
    end

    def expected_name
      File.basename(expected)
    end
  end

  # The explicitly registered vectors (kaleidl-testsuite
  # tools/contract_matrix.py GOLDEN + tools/conformance.py
  # EXTRA_VECTORS): expected map relative to vectors/expected =>
  # [profile, document, catalog]. These are the vectors whose profile
  # name the heuristic cannot derive (golden-tree.json uses
  # iso_iec_label_style, not golden_label_style) or would resolve to a
  # different profile (gb-tree.json and jis-tree.json use the GB
  # 2020/JIS 2019 profiles, not the gb/jis flavor profiles), plus the
  # collection, modules and anchors vectors the conformance kit lists
  # explicitly.
  REGISTERED = {
    "golden-tree-labels.json" => ["iso_iec_label_style.yaml", "golden-tree.json", nil],
    "multi-annex-tree-labels.json" => ["iso_iec_label_style.yaml", "multi-annex-tree.json", nil],
    "list-levels-tree-labels.json" => ["iso_iec_label_style.yaml", "list-levels-tree.json", nil],
    "directives-rules-tree-labels.json" => ["iso_iec_label_style.yaml", "directives-rules-tree.json", nil],
    "clause-prefixed-tree-labels.json" => ["iso_iec_clause_prefixed_label_style.yaml",
                                           "clause-prefixed-tree.json", nil],
    "explicit-number-tree-labels.json" => ["iso_iec_label_style.yaml", "explicit-number-tree.json", nil],
    "vocab-tree-labels.json" => ["vocab-label-style.yaml", "vocab-tree.json", nil],
    "vocab-tree-labels-fr.json" => ["vocab-label-style.yaml", "vocab-tree.json", "labels-fr.json"],
    "mn112a-tree-labels.json" => ["mn112a-label-style.yaml", "mn112a-tree.json", nil],
    "mn112a-tree-labels-fr.json" => ["mn112a-label-style.yaml", "mn112a-tree.json", "labels-fr.json"],
    "sequences-tree-labels.json" => ["mn112-sequences.yaml", "sequences-tree.json", nil],
    "zoo-tree-labels.json" => ["sequence_zoo_label_style.yaml", "zoo-tree.json", nil],
    "gb-tree-labels.json" => ["gb_2020_label_style.yaml", "gb-tree.json", nil],
    "gb-terms-tree-labels.json" => ["gb_2020_label_style.yaml", "gb-terms-tree.json", nil],
    "jis-tree-labels.json" => ["jis_2019_label_style.yaml", "jis-tree.json", nil],
    "numerals-2-tree-labels.json" => ["numerals_2_label_style.yaml", "numerals-2-tree.json", nil],
    "ledger-financial-tree-labels.json" => ["chinese_ledger_financial_label_style.yaml",
                                            "ledger-financial-tree.json", nil],
    "i18n-sota-tree-labels.json" => ["i18n_sota_label_style.yaml", "i18n-sota-tree.json",
                                     "i18n-sota-labels.json"],
    "cldr-plurals-tree-labels.json" => ["cldr_plurals_label_style.yaml", "cldr-plurals-tree.json",
                                        "cldr-plurals-labels.json"],
    "mixed-join-tree-labels.json" => ["mixed_join_label_style.yaml", "mixed-join-tree.json", nil],
    "parent-separator-tree-labels.json" => ["parent_separator_label_style.yaml",
                                            "parent-separator-tree.json", nil],
    "collection-tree-labels.json" => ["collection_label_style.lml", "collection-tree.json", nil],
    "modules-tree-labels.json" => ["modules/child.lml", "modules-tree.json", nil],
    "anchors-tree-labels.json" => ["anchors_label_style.lml", "anchors-tree.json", nil]
  }.freeze

  # expected/<dir>/<name>-labels[-<lang>].json
  LABELS_NAME = /\A(?<base>.+)-labels(?:-(?<lang>[A-Za-z0-9]+))?\z/.freeze

  module_function

  # Every expected labels map in the vendored suite, sorted by path, with
  # its inputs resolved.
  def all
    Dir.glob(File.join(EXPECTED_DIR, "**", "*-labels*.json")).sort.map do |expected|
      relative = expected.delete_prefix("#{EXPECTED_DIR}/")
      profile, document, catalog = resolve(relative)
      if profile.nil? || document.nil?
        raise "cannot resolve a profile and document for vectors/expected/#{relative}"
      end

      Vector.new(profile: profile, document: document, catalog: catalog, expected: relative).freeze
    end
  end

  # [profile, document, catalog] (each relative to the vectors
  # directory) for one expected map relative to vectors/expected.
  def resolve(relative)
    registered = REGISTERED[relative]
    if registered
      profile, document, catalog = registered
      return [
        File.join("profiles", profile),
        File.join("documents", document),
        catalog && File.join("documents", catalog)
      ]
    end

    match = LABELS_NAME.match(File.basename(relative, ".json"))
    raise "cannot parse the expected labels map name vectors/expected/#{relative}" if match.nil?

    heuristic(File.dirname(relative), match[:base], match[:lang])
  end

  # The conformance kit's _heuristic_metadata: an expected map under
  # <dir> mirrors documents/<dir>/<name>-tree.json (or <name>.json), the
  # profile profiles/[<dir>/]<stem>_label_style.lml (hyphens in the stem
  # become underscores; the YAML realization is accepted too), and a
  # catalog documents/[<dir>/]labels-<lang>.json for -labels-<lang>, or
  # documents/[<dir>/]<doc-stem>-labels.json for a CLDR/i18n run.
  def heuristic(dir, base, lang)
    where = dir == "." ? nil : dir
    doc_stem = base.end_with?("-tree") ? base.delete_suffix("-tree") : base
    [profile_of(where, doc_stem), document_of(where, base), catalog_of(where, base, doc_stem, lang)]
  end

  def profile_of(where, doc_stem)
    stem = doc_stem.tr("-", "_")
    first_existing(
      ["profiles", where, "#{stem}_label_style.lml"],
      ["profiles", "#{stem}_label_style.lml"],
      ["profiles", where, "#{stem}.lml"],
      ["profiles", "#{stem}.lml"],
      ["profiles", where, "#{stem}_label_style.yaml"],
      ["profiles", "#{stem}_label_style.yaml"],
      ["profiles", where, "#{stem}.yaml"],
      ["profiles", "#{stem}.yaml"]
    )
  end

  def document_of(where, base)
    first_existing(
      ["documents", where, "#{base}-tree.json"],
      ["documents", where, "#{base}.json"],
      ["documents", "#{base}-tree.json"],
      ["documents", "#{base}.json"]
    )
  end

  def catalog_of(where, base, doc_stem, lang)
    if lang
      first_existing(
        ["documents", where, "labels-#{lang}.json"],
        ["documents", "labels-#{lang}.json"]
      )
    else
      first_existing(
        ["documents", where, "#{doc_stem}-labels.json"],
        ["documents", "#{doc_stem}-labels.json"],
        ["documents", where, "#{base}-labels.json"],
        ["documents", "#{base}-labels.json"]
      )
    end
  end

  # The first candidate path (its nil components skipped) that is a file
  # under the vectors directory, relative to it; nil when none is.
  def first_existing(*candidates)
    candidates.each do |parts|
      candidate = parts.compact.join("/")
      return candidate if File.file?(File.join(VECTORS, candidate))
    end
    nil
  end
end

RSpec.describe "golden-tree parity over the testsuite vectors" do
  vectors = GoldenParity.all

  it "discovers every expected labels map in the vendored suite" do
    on_disk = Dir.glob(File.join(GoldenParity::EXPECTED_DIR, "**", "*-labels*.json"))
    expect(vectors.map { |vector| File.join(VECTORS, "expected", vector.expected) }).to match_array(on_disk)
  end

  vectors.each do |vector|
    it "labels #{vector.document_name} → #{vector.expected_name} byte-exact over {value, reference}" do
      profile = Kaleidl.load_profile(File.join(VECTORS, vector.profile))
      doc = JSON.parse(File.read(File.join(VECTORS, vector.document)))
      labels = vector.catalog &&
               JSON.parse(File.read(File.join(VECTORS, vector.catalog)))

      got = Kaleidl::Engine.new(profile, labels || {}).label(doc["root"])
                           .labels_by_element_id
                           .to_h do |id, label|
        [id, { "assignment" => label.value, "reference" => label.reference }]
      end
      want = JSON.parse(File.read(File.join(VECTORS, "expected", vector.expected)))

      expect(got).to eq(want)
    end
  end
end
