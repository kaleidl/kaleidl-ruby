# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "stringio"
require "tmpdir"

# The `kaleidl` command line (kaleidl/kaleidl-ruby#107): the same labels
# as the engine, over the testsuite vectors, in-process and through the
# shipped executable.
RSpec.describe Kaleidl::CLI do
  let(:exe) { File.expand_path("../exe/kaleidl", __dir__) }
  let(:lib) { File.expand_path("../lib", __dir__) }
  let(:profile) { File.join(VECTORS, "profiles", "iso_iec_label_style.yaml") }
  let(:profile_lml) { File.join(VECTORS, "profiles", "iso_iec_label_style.lml") }
  let(:document) { File.join(VECTORS, "documents", "golden-tree.json") }
  let(:expected) { JSON.parse(File.read(File.join(VECTORS, "expected", "golden-tree-labels.json"))) }

  # [status, stdout, stderr] of an in-process run.
  def run_cli(*argv)
    out, err = capture_run { described_class.run(argv) }
    [capture_status, out, err]
  end

  def capture_status
    @status
  end
  def capture_run
    @status = nil
    out, err = StringIO.new, StringIO.new
    old_out, old_err = $stdout, $stderr
    $stdout, $stderr = out, err
    @status = yield
    [out.string, err.string]
  ensure
    $stdout, $stderr = old_out, old_err
  end

  def file_with(object, suffix)
    file = File.join(Dir.mktmpdir, "case#{suffix}")
    File.write(file, object.is_a?(String) ? object : JSON.generate(object))
    file
  end

  # The non-empty element ids of a document tree, depth-first in document
  # order — the order the manifest format keys its entries by.
  def document_ids(node)
    ids = node["id"].to_s.empty? ? [] : [node["id"]]
    (node["children"] || []).each { |child| ids.concat(document_ids(child)) }
    ids
  end

  describe "label" do
    it "prints the golden-tree labels keyed by element id, as JSON" do
      status, output, = run_cli("label", profile, document)
      expect(status).to eq(0)
      expect(JSON.parse(output)).to eq(expected)
    end

    it "takes the LML realization of the same profile to the same labels" do
      status, output, = run_cli("label", profile_lml, document)
      expect(status).to eq(0)
      expect(JSON.parse(output)).to eq(expected)
    end

    it "prints id, assignment and reference per line with --format text" do
      status, output, = run_cli("label", profile, document, "--format", "text")
      expect(status).to eq(0)
      rows = output.lines.map { |line| line.chomp.split("\t") }
      expect(rows.to_h { |id, assignment, _| [id, assignment] })
        .to eq(expected.transform_values { |label| label["assignment"] })
      expect(rows.to_h { |id, _, reference| [id, reference] })
        .to eq(expected.transform_values { |label| label["reference"] })
    end

    it "prints every label's provenance with --format manifest, in document order" do
      status, output, = run_cli("label", profile, document, "--format", "manifest")
      expect(status).to eq(0)
      manifest = JSON.parse(output)
      root = JSON.parse(File.read(document))["root"]
      expect(manifest.keys).to eq(document_ids(root).select { |id| expected.key?(id) })
      manifest.each do |id, entry|
        expect(entry.keys).to eq(%w[assignment reference hierarchical sequence_value position labeller_id])
        expect(entry["assignment"]).to eq(expected[id]["assignment"])
        expect(entry["reference"]).to eq(expected[id]["reference"])
      end
      expect(manifest["scope"]).to include("hierarchical" => "1", "sequence_value" => "1", "position" => 1,
        "labeller_id" => "clause_labeller")
      expect(manifest["general"]).to include("hierarchical" => "1.1", "position" => 1)
      expect(manifest["fig_arch"]).to include("hierarchical" => "1", "sequence_value" => "1", "position" => 1,
        "labeller_id" => "figure_labeller")
      expect(manifest["note_single"]).to include("reference" => "Clause 2, NOTE", "labeller_id" => "note_labeller")
    end

    it "applies a host label catalog (--catalog): the -fr vector" do
      status, output, = run_cli(
        "label",
        File.join(VECTORS, "profiles", "vocab-label-style.yaml"),
        File.join(VECTORS, "documents", "vocab-tree.json"),
        "--catalog", File.join(VECTORS, "documents", "labels-fr.json")
      )
      want = JSON.parse(File.read(File.join(VECTORS, "expected", "vocab-tree-labels-fr.json")))
      expect(status).to eq(0)
      expect(JSON.parse(output)).to eq(want)
    end

    it "labels from a compiled profile identically to the source" do
      status, output, = run_cli("compile", profile_lml)
      expect(status).to eq(0)
      compiled = file_with(output, ".kaleidl.json")

      status, labels, = run_cli("label", "--compiled", compiled, document)
      expect(status).to eq(0)
      expect(JSON.parse(labels)).to eq(expected)
    end

    it "refuses a compiled profile with a foreign schema tag, with exit 1" do
      foreign = file_with({ "schema" => "kaleidl-profile-compiled/2", "instances" => [] }, ".json")
      status, _, err = run_cli("label", "--compiled", foreign, document)
      expect(status).to eq(1)
      expect(err).to include("unsupported compiled profile schema")
    end

    it "refuses a document whose element has no type, with exit 1" do
      status, _, err = run_cli("label", profile, file_with({ "children" => [] }, ".json"))
      expect(status).to eq(1)
      expect(err).to include("a document element is a JSON object with a type")
    end

    it "is a usage error without a document" do
      status, _, err = run_cli("label", profile)
      expect(status).to eq(2)
      expect(err).to include("usage: kaleidl label")
    end
  end

  describe "verify" do
    def altered_labels
      JSON.parse(JSON.generate(expected))
    end

    it "passes when every carried label is what the profile produces" do
      status, output, = run_cli("verify", profile, document, "--labels", file_with(expected, ".json"))
      expect(status).to eq(0)
      expect(output).to eq("ok\t#{expected.size} labels\n")
    end

    it "catches a deliberately altered label: id, found, expected and provenance, exit 1" do
      altered = altered_labels
      altered["general"]["assignment"] = "1.99"
      status, output, = run_cli("verify", profile, document, "--labels", file_with(altered, ".json"))
      expect(status).to eq(1)
      rows = output.lines.map { |line| line.chomp.split("\t") }
      expect(rows[0]).to eq(
        ["changed", "general", "found=1.99", "expected=1.1", "found_reference=1.1", "expected_reference=1.1",
         "labeller=subclause_labeller", "hierarchical=1.1", "sequence_value=1", "position=1"]
      )
      expect(rows.last).to eq(["drift", "1 of #{expected.size} labels"])
    end

    it "catches an altered reference form" do
      altered = altered_labels
      altered["note_single"]["reference"] = "Clause 9, NOTE"
      status, output, = run_cli("verify", profile, document, "--labels", file_with(altered, ".json"))
      expect(status).to eq(1)
      expect(output).to include("changed\tnote_single\tfound=NOTE\texpected=NOTE\tfound_reference=Clause 9, NOTE\t")
    end

    it "reports a label the profile gives but the document does not carry as missing" do
      altered = altered_labels
      altered.delete("fig_arch")
      status, output, = run_cli("verify", profile, document, "--labels", file_with(altered, ".json"))
      expect(status).to eq(1)
      expect(output).to include("missing\tfig_arch\tfound=\texpected=Figure 1\tfound_reference=\t")
      expect(output).to include("labeller=figure_labeller")
    end

    it "reports a carried label the profile does not give as unexpected" do
      altered = altered_labels.merge("doc" => "0")
      status, output, = run_cli("verify", profile, document, "--labels", file_with(altered, ".json"))
      expect(status).to eq(1)
      expect(output).to include("unexpected\tdoc\tfound=0\texpected=")
    end

    it "reads the labels carried on the tree elements (label, kaleidl-assignment/kaleidl-reference)" do
      tree = JSON.parse(File.read(document))
      attach = lambda do |node|
        label = expected[node["id"]]
        if node["id"] == "general"
          node["kaleidl-assignment"] = label["assignment"]
          node["kaleidl-reference"] = label["reference"]
        elsif label
          node["label"] = label["assignment"]
        end
        (node["children"] || []).each { |child| attach.call(child) }
      end
      attach.call(tree["root"])
      status, output, = run_cli("verify", profile, file_with(tree, ".json"))
      expect(status).to eq(0)
      expect(output).to eq("ok\t#{expected.size} labels\n")
    end

    it "prints a machine report with --format json" do
      altered = altered_labels
      altered["general"]["assignment"] = "1.99"
      status, output, = run_cli(
        "verify", profile, document, "--labels", file_with(altered, ".json"), "--format", "json"
      )
      expect(status).to eq(1)
      report = JSON.parse(output)
      expect(report).to include("ok" => false, "checked" => expected.size)
      expect(report["drift"]).to contain_exactly(
        a_hash_including(
          "id" => "general", "kind" => "changed",
          "found" => { "assignment" => "1.99", "reference" => "1.1" },
          "expected" => { "assignment" => "1.1", "reference" => "1.1" },
          "provenance" => a_hash_including("labeller_id" => "subclause_labeller", "hierarchical" => "1.1")
        )
      )
    end

    it "verifies against a compiled profile identically" do
      _, compiled, = run_cli("compile", profile_lml)
      status, output, = run_cli("verify", "--compiled", file_with(compiled, ".json"), document,
                                "--labels", file_with(expected, ".json"))
      expect(status).to eq(0)
      expect(output).to eq("ok\t#{expected.size} labels\n")
    end

    it "exits 1 when the document carries no labels at all, saying why" do
      status, _, err = run_cli("verify", profile, document)
      expect(status).to eq(1)
      expect(err).to include("no labels found in #{document}")
    end

    it "is a usage error without a document" do
      status, _, err = run_cli("verify", profile)
      expect(status).to eq(2)
      expect(err).to include("usage: kaleidl verify")
    end
  end

  describe "compile" do
    it "prints the compiled-profile envelope of an LML profile, which reloads to the same profile" do
      status, output, = run_cli("compile", profile_lml)
      expect(status).to eq(0)
      expect(output.end_with?("\n")).to be(true)
      expect(JSON.parse(output)["schema"]).to eq(Kaleidl::COMPILED_PROFILE_SCHEMA)
      expect(Kaleidl.load_profile_compiled(output)).to eq(Kaleidl.load_profile(profile_lml))
    end

    it "writes the file it is given and says where" do
      out = File.join(Dir.mktmpdir, "iso.kaleidl.json")
      status, output, = run_cli("compile", profile_lml, out)
      expect(status).to eq(0)
      expect(output).to match(%r{\A#{Regexp.escape(out)}\t\d+ bytes\tkaleidl-profile-compiled/1\n})
      expect(Kaleidl.load_profile_compiled(File.read(out))).to eq(Kaleidl.load_profile(profile_lml))
    end

    it "is a usage error without a profile" do
      status, _, err = run_cli("compile")
      expect(status).to eq(2)
      expect(err).to include("usage: kaleidl compile")
    end
  end

  describe "to-lml" do
    it "prints the canonical LML of a YAML realization, which round-trips" do
      status, output, = run_cli("to-lml", profile)
      expect(status).to eq(0)
      expect(output.end_with?("\n")).to be(true)
      expect(Kaleidl.load_lml(output).to_lml).to eq(output)
      expect(output).to eq(Kaleidl.load_profile(profile).to_lml)
    end
  end

  describe "validate" do
    it "reports each profile and exits 0" do
      status, output, = run_cli("validate", profile, profile_lml)
      expect(status).to eq(0)
      expect(output.lines.size).to eq(2)
      expect(output).to match(/^ok\t#{Regexp.escape(profile)}\t\d+ instances$/)
    end

    it "exits 1 on a profile that fails to load, after validating the rest" do
      broken = file_with({ "schema" => "not-a-schema", "instances" => [] }, ".yaml")
      status, output, err = run_cli("validate", broken, profile)
      expect(status).to eq(1)
      expect(err).to include("kaleidl: #{broken}: ")
      expect(output).to match(/^ok\t#{Regexp.escape(profile)}\t\d+ instances$/)
    end
  end

  describe "lint" do
    let(:smelly) do
      file_with(<<~YAML, ".yaml")
        schema: mn112/1
        instances:
        - name: Style
          type: LabelStyle
          properties:
            name: "Lint style"
            contexts: [ref: DocContext]
            labellers: ["id:clause_labeller"]
        - name: DocContext
          type: LabelContext
          properties: { name: doc }
        - name: EmptyContext
          type: LabelContext
          properties: { name: empty }
        - name: clause_labeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: DocContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
        - name: other_labeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: DocContext}
            type: subclause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
        - name: dead_labeller
          type: Labeller
          properties: { id: dead, context: {ref: DocContext}, type: figure }
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
        - name: DecimalNumericSequence
          type: NumericSequence
          properties: { format: decimal }
      YAML
    end

    it "reports a clean profile and exits 0" do
      status, output, = run_cli("lint", profile)
      expect(status).to eq(0)
      expect(output).to eq("#{profile}\tok\t0 findings\n")
    end

    it "prints one finding per line and exits 0 when only warnings are found" do
      status, output, = run_cli("lint", File.join(VECTORS, "profiles", "vocab-label-style.yaml"))
      expect(status).to eq(0)
      expect(output).to include("\twarning\tcontext_without_labeller\tAnnexClauseContext\t")
    end

    it "reports every check in JSON and exits 1 on an error finding" do
      status, output, = run_cli("lint", smelly, "--format", "json")
      expect(status).to eq(1)
      findings = JSON.parse(output)[smelly]
      expect(findings.first["severity"]).to eq("error")
      expect(findings.select { |f| f["instance"] == "dead_labeller" }.map { |f| f["code"] })
        .to eq(%w[labeller_without_template unreachable_instance])
      expect(findings.select { |f| f["instance"] == "EmptyContext" }.map { |f| f["code"] })
        .to eq(%w[context_without_labeller unreachable_instance])
      expect(findings.select { |f| f["instance"] == "other_labeller" }.map { |f| f["code"] })
        .to eq(%w[duplicate_labeller_id unreachable_instance])
      expect(findings.select { |f| f["instance"] == "DecimalNumericSequence" }.map { |f| f["code"] })
        .to eq(["sequence_shadows_builtin"])
    end

    it "emits SARIF 2.1.0 JSON with --sarif and exits 1 on an error finding" do
      status, output, = run_cli("lint", smelly, "--sarif")
      expect(status).to eq(1)
      sarif = JSON.parse(output)
      run = sarif["runs"].first
      expect(sarif["version"]).to eq("2.1.0")
      expect(run["results"].length).to eq(Kaleidl.lint(Kaleidl.load_profile(smelly)).length)
      expect(run["results"].map { |result| result["ruleId"] })
        .to include("KALEIDL_LABELLER_WITHOUT_TEMPLATE", "KALEIDL_UNREACHABLE_INSTANCE")
      expect(run["results"].map { |result| result["level"] })
        .to include("error", "warning")
    end

    it "emits an empty SARIF run with --sarif and exits 0 when only warnings are found" do
      status, output, = run_cli("lint", File.join(VECTORS, "profiles", "vocab-label-style.yaml"), "--sarif")
      expect(status).to eq(0)
      sarif = JSON.parse(output)
      expect(sarif["version"]).to eq("2.1.0")
      expect(sarif["runs"].first["results"].length).to eq(2)
      expect(sarif["runs"].first["results"].map { |result| result["ruleId"] }.uniq)
        .to eq(["KALEIDL_CONTEXT_WITHOUT_LABELLER"])
    end

    it "is a usage error without a profile" do
      status, _, err = run_cli("lint")
      expect(status).to eq(2)
      expect(err).to include("usage: kaleidl lint")
    end
  end

  describe "version" do
    it "prints the gem version and the engine version" do
      status, output, = run_cli("version")
      expect(status).to eq(0)
      expect(output).to eq("kaleidl #{Kaleidl::VERSION} (engine #{Kaleidl.version})\n")
    end
  end

  describe "no or unknown command" do
    it "exits 2 on no command" do
      status, _, err = run_cli
      expect(status).to eq(2)
      expect(err).to include("no command given")
    end

    it "exits 2 on an unknown command" do
      status, _, err = run_cli("frobnicate")
      expect(status).to eq(2)
      expect(err).to include('unknown command "frobnicate"')
    end

    it "prints the usage on help" do
      status, output, = run_cli("help")
      expect(status).to eq(0)
      expect(output).to include("usage: kaleidl <command>")
    end
  end

  describe "the executable" do
    def run_exe(*argv)
      Open3.capture3({ "RUBYLIB" => lib }, RbConfig.ruby, exe, *argv)
    end

    it "labels golden-tree.json to the expected map" do
      out, err, status = run_exe("label", profile, document)
      expect(err).to be_empty
      expect(status.exitstatus).to eq(0)
      expect(JSON.parse(out)).to eq(expected)
    end

    it "prints the manifest of golden-tree.json with the same two forms per label" do
      out, err, status = run_exe("label", profile, document, "--format", "manifest")
      expect(err).to be_empty
      expect(status.exitstatus).to eq(0)
      manifest = JSON.parse(out)
      expect(manifest.transform_values { |entry| entry.slice("assignment", "reference") }).to eq(expected)
    end

    it "exits 1 on a missing document, saying why" do
      out, err, status = run_exe("label", profile, "/nonexistent/document.json")
      expect(out).to be_empty
      expect(status.exitstatus).to eq(1)
      expect(err).to include("kaleidl: ")
    end

    it "prints the version" do
      out, err, status = run_exe("version")
      expect(err).to be_empty
      expect(status.exitstatus).to eq(0)
      expect(out).to eq("kaleidl #{Kaleidl::VERSION} (engine #{Kaleidl.version})\n")
    end
  end
end
