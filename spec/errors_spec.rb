# frozen_string_literal: true

require "spec_helper"

# The native extension maps the core's typed failure enum onto the Ruby
# error hierarchy: Kaleidl::Error common base with ParseError /
# ResolutionError / SequenceExhaustedError.
RSpec.describe "Kaleidl error hierarchy" do
  it "defines the typed error classes under Kaleidl::Error" do
    expect(Kaleidl::Error).to be < StandardError
    expect(Kaleidl::ParseError).to be < Kaleidl::Error
    expect(Kaleidl::ResolutionError).to be < Kaleidl::Error
    expect(Kaleidl::SequenceExhaustedError).to be < Kaleidl::Error
  end

  it "maps a parse failure to Kaleidl::ParseError" do
    expect { Kaleidl.load_lml("instance S < LabelStyle {") }
      .to raise_error(Kaleidl::ParseError)
  end

  it "maps an unresolved reference to Kaleidl::ResolutionError" do
    source = "instance S < LabelStyle { labellers = [ref:(Missing)] }\n"
    expect { Kaleidl.load_lml(source) }
      .to raise_error(Kaleidl::ResolutionError)
    expect { Kaleidl.sequence_value("NoSuchSequence", 1) }
      .to raise_error(Kaleidl::ResolutionError)
  end

  it "maps an exhausted sequence to Kaleidl::SequenceExhaustedError" do
    sequence = {
      "type" => "CharacterSequence",
      "properties" => {
        "characters" => %w[a b c],
        "expansion_rule" => "none",
      },
    }
    expect { Kaleidl.sequence_value(sequence, 4) }
      .to raise_error(Kaleidl::SequenceExhaustedError)
  end

  it "raises the base Kaleidl::Error for an unknown labeling format" do
    sequence = {
      "type" => "NumericSequence",
      "properties" => { "format" => "bogus" },
    }
    expect { Kaleidl.sequence_value(sequence, 1) }
      .to raise_error(Kaleidl::Error, /unknown labeling format/)
  end

  it "raises the base Kaleidl::Error for malformed arguments" do
    expect { Kaleidl.sequence_value(123, 1) }
      .to raise_error(Kaleidl::Error)
  end
end
