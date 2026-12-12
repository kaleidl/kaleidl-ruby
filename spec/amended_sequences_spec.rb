# frozen_string_literal: true

require "spec_helper"

# The fourteen amended built-ins (MN 112 metanorma/docs#16, #17) through
# the native engine. The values asserted here are the numerals-2 vector's
# own expected labels (kaleidl/kaleidl-testsuite v0.1.3), so the registry
# and the labeling run are both pinned to the published oracle.
AMENDED_BUILTINS = {
  "CircledNumericSequence" => "①",
  "ParenthesizedNumericSequence" => "⑴",
  "CJKCircledNumericSequence" => "㊀",
  "ThaiNumericSequence" => "๑",
  "DevanagariNumericSequence" => "१",
  "BengaliNumericSequence" => "১",
  "KhmerNumericSequence" => "១",
  "LaoNumericSequence" => "໑",
  "MyanmarNumericSequence" => "၁",
  "ExtendedArabicNumericSequence" => "۱",
  "ArmenianNumericSequence" => "Ա",
  "GeorgianNumericSequence" => "ა",
  "EthiopicNumericSequence" => "፩",
  "ChineseLedgerNumericSequence" => "壹"
}.freeze

# The composed forms: counting a tradition on from 11 composes its
# compound numeral instead of falling back to decimal.
AMENDED_COMPOUNDS = {
  "CJKCircledNumericSequence" => "十一",
  "ArmenianNumericSequence" => "ԺԱ",
  "GeorgianNumericSequence" => "ია",
  "EthiopicNumericSequence" => "፲፩",
  "ChineseLedgerNumericSequence" => "拾壹"
}.freeze

RSpec.describe "the amended sequences through the native engine" do
  describe ".sequence_value over the fourteen amended built-ins" do
    AMENDED_BUILTINS.each do |name, numeral|
      it "renders #{name} at position 1" do
        expect(Kaleidl.sequence_value(name, 1)).to eq(numeral)
      end
    end

    AMENDED_COMPOUNDS.each do |name, numeral|
      it "composes #{name} at position 11" do
        expect(Kaleidl.sequence_value(name, 11)).to eq(numeral)
      end
    end
  end

  describe "labelling the numerals-2 tree" do
    let(:profile) do
      Kaleidl.load_profile(File.join(VECTORS, "profiles", "numerals_2_label_style.yaml"))
    end
    let(:document) do
      JSON.parse(File.read(File.join(VECTORS, "documents", "numerals-2-tree.json")))
    end
    let(:expected) do
      JSON.parse(File.read(File.join(VECTORS, "expected", "numerals-2-tree-labels.json")))
    end
    let(:labels) do
      Kaleidl::Engine.new(profile, {}).label(document["root"]).labels_by_element_id
    end

    # One element per tradition, each the first item of its run: the
    # assigned value must be the tradition's own numeral 1, not "1".
    { "cir1" => "①", "tha1" => "๑", "arm1" => "Ա", "led1" => "壹" }.each do |id, numeral|
      it "labels #{id} as #{numeral}" do
        expect(labels[id].value).to eq(numeral)
        expect(labels[id].value).to eq(expected[id]["assignment"])
      end
    end
  end
end
