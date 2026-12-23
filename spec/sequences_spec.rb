# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Kaleidl sequences" do
  describe ".sequence_value" do
    it "evaluates a builtin registry sequence by name" do
      expect(Kaleidl.sequence_value("DecimalNumericSequence", 42)).to eq("42")
      expect(Kaleidl.sequence_value("AlphaUpperNumericSequence", 3)).to eq("C")
    end

    it "evaluates a sequence spec Hash" do
      spec = {
        "type" => "NumericSequence",
        "properties" => { "initial_value" => 10, "increment" => 2, "format" => "decimal" }
      }

      expect(Kaleidl.sequence_value(spec, 2)).to eq("12")
    end

    it "resolves base_sequence references against the builtin registry" do
      spec = {
        "type" => "NumericSequence",
        "properties" => { "base_sequence" => "RomanUpperNumericSequence" }
      }

      expect(Kaleidl.sequence_value(spec, 2)).to eq("II")
    end

    it "resolves base_sequence references through the lookup table first" do
      spec = {
        "type" => "NumericSequence",
        "properties" => { "base_sequence" => "RomanUpperNumericSequence" }
      }
      lookup = {
        "RomanUpperNumericSequence" => {
          "type" => "NumericSequence",
          "properties" => { "format" => "decimal" }
        }
      }

      expect(Kaleidl.sequence_value(spec, 2, lookup)).to eq("2")
    end

    it "resolves a name through the lookup table before the builtin registry" do
      lookup = {
        "FancySeq" => {
          "type" => "NumericSequence",
          "properties" => { "initial_value" => 5, "format" => "decimal" }
        }
      }

      expect(Kaleidl.sequence_value("FancySeq", 1, lookup)).to eq("5")
    end

    it "raises ResolutionError on an undefined sequence name" do
      expect { Kaleidl.sequence_value("NoSuchSequence", 1) }
        .to raise_error(Kaleidl::ResolutionError, /undefined sequence: "NoSuchSequence"/)
    end
  end

  describe ".lookup_sequence" do
    it "returns the builtin MN 112 sequence spec Hash" do
      spec = Kaleidl.lookup_sequence("RomanUpperNumericSequence")

      expect(spec).to include(
        "name" => "RomanUpperNumericSequence",
        "type" => "NumericSequence"
      )
      expect(spec["properties"]).to include("format" => "roman_upper")
    end

    it "returns nil for an unregistered name" do
      expect(Kaleidl.lookup_sequence("NoSuchSequence")).to be_nil
    end
  end

  describe ".version" do
    it "reports the gem version" do
      expect(Kaleidl.version).to eq(Kaleidl::VERSION)
    end
  end
end
