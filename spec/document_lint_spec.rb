# frozen_string_literal: true

require "spec_helper"
require "precono"

# Document lint (kaleidl/kaleidl-rs#136): `lint_document` checks a
# content tree without a profile — missing and duplicate element ids,
# self and dangling targets — in depth-first pre-order with a fixed
# per-element finding order, and maps onto the Precono profile.
RSpec.describe "document lint (kaleidl/kaleidl-rs#136)" do
  def el(type, id, target: nil, children: [])
    Kaleidl::ContentElement.new(
      type: type, id: id, target: target, children: children
    )
  end

  def summary(findings)
    findings.map do |finding|
      [finding.code, finding.severity, finding.element, finding.message]
    end
  end

  def assert_valid_diagnostic(diagnostic)
    expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
    expect(
      Precono.validate_with_registry(
        "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
      ),
    ).to be_empty
  end

  describe "Kaleidl.lint_document" do
    it "reports no finding for a clean tree" do
      tree = el("document", "doc", children: [
        el("clause", "c1", children: [el("note", "n1", target: "c1")]),
        el("clause", "c2", target: "n1")
      ])

      expect(Kaleidl.lint_document(tree)).to eq([])
    end

    it "reports missing_element_id with the element type and a nil element" do
      tree = el("document", "doc", children: [
        el("clause", "", children: [
          el("note", "", children: [el("list_item", "")])
        ])
      ])

      expect(summary(Kaleidl.lint_document(tree))).to eq([
        ["missing_element_id", "warning", nil, "Element of type 'clause' has no id."],
        ["missing_element_id", "warning", nil, "Element of type 'note' has no id."],
        ["missing_element_id", "warning", nil, "Element of type 'list_item' has no id."]
      ])
    end

    it "reports every duplicate after the first occurrence" do
      tree = el("document", "doc", children: [
        el("clause", "x"),
        el("note", "x"),
        el("clause", "doc", children: [el("clause", "x")])
      ])

      expect(summary(Kaleidl.lint_document(tree))).to eq([
        ["duplicate_element_id", "error", "x", "Element id 'x' is used by more than one element."],
        ["duplicate_element_id", "error", "doc", "Element id 'doc' is used by more than one element."],
        ["duplicate_element_id", "error", "x", "Element id 'x' is used by more than one element."]
      ])
    end

    it "reports a self-targeting element" do
      tree = el("document", "doc", children: [el("clause", "loop", target: "loop")])

      expect(summary(Kaleidl.lint_document(tree))).to eq([
        ["self_target", "error", "loop", "Element 'loop' targets itself."]
      ])
    end

    it "reports dangling targets with or without an element id" do
      tree = el("document", "doc", children: [
        el("clause", "c1", target: "ghost"),
        el("note", "", target: "phantom"),
        # A target that exists later in the tree resolves.
        el("clause", "c2", target: "c3"),
        el("clause", "c3")
      ])

      expect(summary(Kaleidl.lint_document(tree))).to eq([
        ["dangling_target", "error", "c1", "Element 'c1' targets unknown element id 'ghost'."],
        ["missing_element_id", "warning", nil, "Element of type 'note' has no id."],
        ["dangling_target", "error", nil, "Element without id targets unknown element id 'phantom'."]
      ])
    end

    it "follows the fixed per-element order in depth-first pre-order" do
      tree = el("document", "root", children: [
        # branch subtree first (depth-first pre-order).
        el("clause", "branch", children: [
          el("clause", "dup", children: [el("note", "")])
        ]),
        # A duplicate id with a dangling target: duplicate then dangling.
        el("clause", "dup", target: "ghost"),
        # An element naming an earlier id: duplicate, then self_target.
        el("clause", "dup", target: "dup", children: [
          el("note", "", target: "nobody")
        ])
      ])

      expect(summary(Kaleidl.lint_document(tree))).to eq([
        ["missing_element_id", "warning", nil, "Element of type 'note' has no id."],
        ["duplicate_element_id", "error", "dup", "Element id 'dup' is used by more than one element."],
        ["dangling_target", "error", "dup", "Element 'dup' targets unknown element id 'ghost'."],
        ["duplicate_element_id", "error", "dup", "Element id 'dup' is used by more than one element."],
        ["self_target", "error", "dup", "Element 'dup' targets itself."],
        ["missing_element_id", "warning", nil, "Element of type 'note' has no id."],
        ["dangling_target", "error", nil, "Element without id targets unknown element id 'nobody'."]
      ])
    end

    it "returns DocumentFinding values carrying code, severity, element (nil when absent) and message" do
      tree = el("document", "doc", children: [
        el("clause", "loop", target: "loop"),
        el("note", "")
      ])

      findings = Kaleidl.lint_document(tree)

      expect(findings).to eq([
        Kaleidl::DocumentFinding.new(
          code: "self_target", severity: "error", element: "loop",
          message: "Element 'loop' targets itself."
        ),
        Kaleidl::DocumentFinding.new(
          code: "missing_element_id", severity: "warning", element: nil,
          message: "Element of type 'note' has no id."
        )
      ])
      expect(findings).to all(be_a(Kaleidl::DocumentFinding))
      expect(findings).to be_frozen
      expect(findings[0].code).to eq("self_target")
      expect(findings[0]["code"]).to eq("self_target")
      expect(findings[0][:code]).to eq("self_target")
      expect(findings[1].element).to be_nil
      expect(findings[1]).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(findings)).to be(true)
      end
    end

    it "accepts a Hash tree as well as ContentElements" do
      tree = {
        "root" => {
          "type" => "document", "id" => "doc",
          "children" => [{ "type" => "clause", "id" => "loop", "target" => "loop" }]
        }
      }

      expect(Kaleidl.lint_document(tree["root"]).map(&:code)).to eq(["self_target"])
    end
  end

  describe "Kaleidl.document_lint_diagnostics" do
    let(:tree) do
      el("document", "doc", children: [
        el("clause", "loop", target: "loop"),
        el("clause", "c1", target: "ghost"),
        el("note", ""),
        el("clause", "dup"),
        el("clause", "dup")
      ])
    end
    let(:findings) { Kaleidl.lint_document(tree) }

    it "maps codes, severities, messages and the attribute element metadata" do
      diagnostics = Kaleidl.document_lint_diagnostics(findings)

      expect(diagnostics.size).to eq(findings.size)
      expect(diagnostics).to all(be_a(Precono::Diagnostic))
      findings.zip(diagnostics).each do |finding, diagnostic|
        expect(diagnostic.source).to eq("kaleidl")
        expect(diagnostic.message).to eq(finding.message)
        expect(diagnostic.severity).to eq(finding.severity)
        expect(diagnostic.metadata&.fetch("kaleidl.element", nil)).to eq(finding.element)
        expect(diagnostic.classification).to eq("public")
        assert_valid_diagnostic(diagnostic)
      end

      expect(diagnostics.map(&:code)).to eq([
        "KALEIDL_SELF_TARGET",
        "KALEIDL_DANGLING_TARGET",
        "KALEIDL_MISSING_ELEMENT_ID",
        "KALEIDL_DUPLICATE_ELEMENT_ID"
      ])
      expect(diagnostics[0].severity).to eq("error")
      expect(diagnostics[2].severity).to eq("warning")
      expect(diagnostics[2].metadata).to be_nil
      expect(diagnostics[0].metadata).to eq("kaleidl.element" => "loop")
    end

    it "projects to SARIF through Precono.to_sarif" do
      diagnostics = Kaleidl.document_lint_diagnostics(findings)
      sarif = Precono.to_sarif(diagnostics)

      expect(sarif["version"]).to eq("2.1.0")
      expect(sarif.dig("runs", 0, "tool", "driver", "name")).to eq("precono")
      rule_ids = sarif.dig("runs", 0, "tool", "driver", "rules").map { |rule| rule["id"] }
      expect(rule_ids).to include(
        "KALEIDL_SELF_TARGET", "KALEIDL_DANGLING_TARGET",
        "KALEIDL_MISSING_ELEMENT_ID", "KALEIDL_DUPLICATE_ELEMENT_ID"
      )
      results = sarif.dig("runs", 0, "results")
      expect(results.map { |result| result["ruleId"] }).to eq(diagnostics.map(&:code))
    end

    it "maps an unrecognized finding code to KALEIDL_ERROR" do
      finding = Kaleidl::DocumentFinding.new(
        code: "other", severity: "warning", element: nil, message: "x"
      )
      diagnostic = finding.diagnostic

      expect(diagnostic.code).to eq("KALEIDL_ERROR")
      expect(diagnostic.metadata).to be_nil
      assert_valid_diagnostic(diagnostic)
    end
  end
end
