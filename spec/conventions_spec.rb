# frozen_string_literal: true

require "spec_helper"

# The convention profile library (kaleidl/kaleidl-testsuite#121), embedded
# from the testsuite's data/conventions.json.
RSpec.describe Kaleidl::Conventions do
  let(:catalogue) do
    JSON.parse(File.read(File.expand_path("../lib/kaleidl/conventions.json", __dir__)))
  end

  it "carries the kaleidl-conventions/1 catalogue with the seven conventions in catalogue order" do
    expect(catalogue["schema"]).to eq("kaleidl-conventions/1")
    expect(described_class.ids).to eq(%w[ietf-rfc ieee-sa legal patents academic book markdown-docs])
    expect(described_class.all.size).to eq(7)
    expect(described_class.ids).to eq(catalogue["conventions"].map { |entry| entry["id"] })
  end

  it "embeds each convention's title, description, LML and YAML verbatim" do
    catalogue["conventions"].each do |entry|
      convention = described_class.find(entry["id"])
      expect(convention.title).to eq(entry["title"])
      expect(convention.description).to eq(entry["description"])
      expect(convention.lml).to eq(entry["lml"])
      expect(convention.yaml).to eq(entry["yaml"])
    end
  end

  it "returns frozen conventions and the same record from find" do
    expect(described_class.all).to be_frozen
    described_class.all.each do |convention|
      expect(convention).to be_frozen
      expect(convention.lml).to be_frozen
      expect(convention.yaml).to be_frozen
      expect(described_class.find(convention.id)).to equal(convention)
    end
    expect(described_class.find("no-such-convention")).to be_nil
  end
end
