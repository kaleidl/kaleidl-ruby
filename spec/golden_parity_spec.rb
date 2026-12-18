# frozen_string_literal: true

require "spec_helper"

# Golden-tree parity: over every testsuite vector run the engine must
# reproduce the expected labels map byte-exact over {assignment,
# reference} — the same parameterized loop the other runtimes drive
# (kaleidl-py tests/test_golden.py VECTOR_SETS, kaleidl-rs
# tests/golden_parity.rs).
VECTOR_SETS = [
  ["iso_iec_label_style.yaml", "golden-tree.json",
   "golden-tree-labels.json", nil],
  ["iso_iec_label_style.yaml", "multi-annex-tree.json",
   "multi-annex-tree-labels.json", nil],
  ["iso_iec_label_style.yaml", "list-levels-tree.json",
   "list-levels-tree-labels.json", nil],
  ["iso_iec_label_style.yaml", "directives-rules-tree.json",
   "directives-rules-tree-labels.json", nil],
  ["iso_iec_label_style.yaml", "explicit-number-tree.json",
   "explicit-number-tree-labels.json", nil],
  ["vocab-label-style.yaml", "vocab-tree.json",
   "vocab-tree-labels.json", nil],
  ["vocab-label-style.yaml", "vocab-tree.json",
   "vocab-tree-labels-fr.json", "labels-fr.json"],
  ["mn112a-label-style.yaml", "mn112a-tree.json",
   "mn112a-tree-labels.json", nil],
  ["mn112a-label-style.yaml", "mn112a-tree.json",
   "mn112a-tree-labels-fr.json", "labels-fr.json"],
  ["mn112-sequences.yaml", "sequences-tree.json",
   "sequences-tree-labels.json", nil],
  ["sequence_zoo_label_style.yaml", "zoo-tree.json",
   "zoo-tree-labels.json", nil],
  ["gb_2020_label_style.yaml", "gb-tree.json",
   "gb-tree-labels.json", nil],
  ["gb_2020_label_style.yaml", "gb-terms-tree.json",
   "gb-terms-tree-labels.json", nil],
  ["jis_2019_label_style.yaml", "jis-tree.json",
   "jis-tree-labels.json", nil],
  ["numerals_2_label_style.yaml", "numerals-2-tree.json",
   "numerals-2-tree-labels.json", nil],
  ["chinese_ledger_financial_label_style.yaml", "ledger-financial-tree.json",
   "ledger-financial-tree-labels.json", nil],
  ["i18n_sota_label_style.yaml", "i18n-sota-tree.json",
   "i18n-sota-tree-labels.json", "i18n-sota-labels.json"],
  ["cldr_plurals_label_style.yaml", "cldr-plurals-tree.json",
   "cldr-plurals-tree-labels.json", "cldr-plurals-labels.json"],
  ["mixed_join_label_style.yaml", "mixed-join-tree.json",
   "mixed-join-tree-labels.json", nil],
  ["parent_separator_label_style.yaml", "parent-separator-tree.json",
   "parent-separator-tree-labels.json", nil]
].freeze

RSpec.describe "golden-tree parity over the testsuite vectors" do
  VECTOR_SETS.each do |(profile_name, document_name, expected_name, labels_name)|
    it "labels #{document_name} → #{expected_name} byte-exact over {value, reference}" do
      profile = Kaleidl.load_profile(File.join(VECTORS, "profiles", profile_name))
      doc = JSON.parse(File.read(File.join(VECTORS, "documents", document_name)))
      labels = labels_name &&
               JSON.parse(File.read(File.join(VECTORS, "documents", labels_name)))

      got = Kaleidl::Engine.new(profile, labels || {}).label(doc["root"])
                           .labels_by_element_id
                           .to_h do |id, label|
        [id, { "assignment" => label.value, "reference" => label.reference }]
      end
      want = JSON.parse(File.read(File.join(VECTORS, "expected", expected_name)))

      expect(got).to eq(want)
    end
  end
end
