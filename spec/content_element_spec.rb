# frozen_string_literal: true

require "spec_helper"

RSpec.describe Kaleidl::ContentElement do
  let(:profile) do
    Kaleidl.load_profile(File.expand_path("../vectors/profiles/iso_iec_label_style.yaml", __dir__))
  end

  it "labels a tree built from typed ContentElement instances" do
    doc = described_class.new(id: "doc", type: "document", context: "DocumentContext")
    c1 = doc.add_child(described_class.new(id: "c1", type: "clause", context: "ClauseContext"))
    c1.add_child(described_class.new(id: "c1_1", type: "subclause"))
    c_bis = doc.add_child(described_class.new(id: "c_bis", type: "clause", number: "3bis", context: "ClauseContext"))
    c_bis.add_child(described_class.new(id: "c_bis_1", type: "subclause"))

    labels = Kaleidl::Engine.new(profile).label(doc).labels_by_element_id

    expect(labels["c1"].value).to eq("1")
    expect(labels["c1"].reference).to eq("Clause 1")
    expect(labels["c1_1"].value).to eq("1.1")
    expect(labels["c_bis"].value).to eq("3bis")
    expect(labels["c_bis_1"].value).to eq("3bis.1")
  end

  it "supports label_context alias and depth-first Enumerable traversal" do
    root = described_class.new(id: "r", type: "document", label_context: "DocumentContext")
    a = root.add_child(described_class.new(id: "a", type: "clause"))
    b = a.add_child(described_class.new(id: "b", type: "subclause"))

    expect(root.context).to eq("DocumentContext")
    expect(root.label_context).to eq("DocumentContext")
    expect(root.map(&:id)).to eq(%w[r a b])
    expect(b.type).to eq("subclause")
  end
end
