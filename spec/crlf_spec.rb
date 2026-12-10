# frozen_string_literal: true

require "spec_helper"
require "tempfile"

# CRLF regression (the windows leg of kaleidl/kaleidl-ruby#8): a CRLF
# .lml profile must parse identically to its LF twin, with no \r
# surviving into any mapped value. The core normalizes line endings
# once at the load input (kaleidl-rs a9f0c77); the binding inherits
# the fix through its pin.
RSpec.describe "Kaleidl.load_profile on CRLF input" do
  let(:lf_source) do
    <<~LML
      LabelContext "Doc" {
        name = "document"
      }
      Labeller "ClauseLabeller" {
        id = "clause_labeller"
        context = ref:(Doc)
        type = "clause"
        definition "one line"
      }
    LML
  end

  def load_profile_source(source)
    file = Tempfile.new(["kaleidl_crlf", ".lml"])
    begin
      file.write(source)
      file.close
      Kaleidl.load_profile(file.path)
    ensure
      file.close
      file.unlink
    end
  end

  it "parses a CRLF .lml profile identically to its LF twin" do
    crlf = load_profile_source(lf_source.gsub("\n", "\r\n"))
    lf = load_profile_source(lf_source)

    expect(crlf).to eq(lf)
  end

  it "leaves no carriage return in a mapped definition value" do
    profile = load_profile_source(lf_source.gsub("\n", "\r\n"))
    labeller = profile["instances"].find { |entry| entry["name"] == "ClauseLabeller" }

    expect(labeller["properties"]["definition"]).to eq("one line")
    expect(labeller["properties"]["definition"]).not_to include("\r")
  end

  it "parses a CRLF LML source string identically to its LF twin" do
    expect(Kaleidl.load_lml(lf_source.gsub("\n", "\r\n")))
      .to eq(Kaleidl.load_lml(lf_source))
  end
end
