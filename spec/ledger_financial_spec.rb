# frozen_string_literal: true

require "spec_helper"

# The financial-instrument form of the Chinese ledger numerals (MN 112
# "Ledger numerals", the ledger-conventions amendment) through the native
# engine. The two ledger conventions are distinct built-ins that differ at
# the tens position: the counter form (`ChineseLedgerNumericSequence`)
# drops its lone unit before the tens marker — 10 拾, 11 拾壹 — where the
# financial form carries it, 10 壹拾, 11 壹拾壹. The hundreds and the
# thousands never drop their unit, so they take no extra one, and an empty
# position inside a compound reads 零.
LEDGER_FINANCIAL_SEQUENCE = "ChineseLedgerFinancialNumericSequence"
LEDGER_COUNTER_SEQUENCE = "ChineseLedgerNumericSequence"

LEDGER_FINANCIAL_FORM = {
  10 => "壹拾",
  11 => "壹拾壹",
  105 => "壹佰零伍",
  1010 => "壹仟零壹拾",
  10_000 => "壹万"
}.freeze

RSpec.describe LEDGER_FINANCIAL_SEQUENCE do
  describe ".sequence_value" do
    LEDGER_FINANCIAL_FORM.each do |position, numeral|
      it "renders position #{position} as #{numeral}" do
        expect(Kaleidl.sequence_value(LEDGER_FINANCIAL_SEQUENCE, position)).to eq(numeral)
      end
    end
  end

  describe ".lookup_sequence" do
    it "is registered under its MN 112 class name" do
      spec = Kaleidl.lookup_sequence(LEDGER_FINANCIAL_SEQUENCE)

      expect(spec).to include(
        "name" => LEDGER_FINANCIAL_SEQUENCE,
        "type" => "NumericSequence"
      )
      expect(spec["properties"]).to include("format" => "chinese_ledger_financial")
    end
  end

  describe "against the counter form of the same numerals" do
    it "differs only at the tens position" do
      expect(Kaleidl.sequence_value(LEDGER_COUNTER_SEQUENCE, 10)).to eq("拾")
      expect(Kaleidl.sequence_value(LEDGER_FINANCIAL_SEQUENCE, 10)).to eq("壹拾")
    end

    it "marks the empty position the counter form leaves unspoken" do
      expect(Kaleidl.sequence_value(LEDGER_COUNTER_SEQUENCE, 105)).to eq("壹佰伍")
      expect(Kaleidl.sequence_value(LEDGER_FINANCIAL_SEQUENCE, 105)).to eq("壹佰零伍")
    end

    it "agrees with it below the tens" do
      expect(Kaleidl.sequence_value(LEDGER_COUNTER_SEQUENCE, 1))
        .to eq(Kaleidl.sequence_value(LEDGER_FINANCIAL_SEQUENCE, 1))
    end
  end
end
