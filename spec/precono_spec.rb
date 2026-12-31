# frozen_string_literal: true

require "spec_helper"
require "precono"

RSpec.describe "Kaleidl Precono integration" do
  # A real handler recording every message handed to it (no doubles).
  let(:recorder_class) do
    Class.new do
      attr_reader :diagnostics, :events

      def initialize
        @diagnostics = []
        @events = []
      end

      def emit_diagnostic(diagnostic)
        @diagnostics << diagnostic
      end

      def emit_log_event(event)
        @events << event
      end
    end
  end

  let(:sink) { recorder_class.new }

  describe Kaleidl::Diagnostics do
    it "declares a valid kaleidl profile" do
      profile = Kaleidl.precono_profile
      expect(Precono.validate_profile(profile)).to be_empty
      expect(profile["source"]).to eq("kaleidl")
      expect(profile["channels"].map { |channel| channel["name"] })
        .to include("kaleidl.profile")
    end

    it "exposes a frozen, shareable profile" do
      expect(Kaleidl.precono_profile).to be_frozen
      if defined?(Ractor)
        expect(Ractor.shareable?(Kaleidl.precono_profile)).to be(true)
      end
    end

    it "exposes the declared channels through the provider API" do
      expect(Kaleidl.precono_channels).to eq(Kaleidl.precono_profile["channels"])
      expect(described_class.channels.map { |channel| channel["name"] })
        .to include("kaleidl.profile")
    end

    it "declares the 0.3.0 classifications on the channel and extensions" do
      profile = Kaleidl.precono_profile
      expect(profile["schema_version"]).to eq(Precono::SCHEMA_VERSION)
      channel = profile["channels"].find { |candidate| candidate["name"] == "kaleidl.profile" }
      expect(channel["classification"]).to eq("internal")
      expect(profile["extensions"]["kaleidl.path"]["classification"]).to eq("internal")
      expect(profile["extensions"]["kaleidl.instance"]["classification"]).to eq("public")
      expect(Precono.validate_profile(profile)).to be_empty
    end

    it "builds a valid diagnostic for a declared code" do
      diagnostic = described_class.diagnostic(
        code: "KALEIDL_NO_PROFILE_ATTRIBUTE",
        message: "no profile attribute",
      )
      expect(diagnostic).to be_a(Precono::Diagnostic)
      expect(diagnostic.source).to eq("kaleidl")
      expect(diagnostic.severity).to eq("warning")
      expect(diagnostic.classification).to eq("internal")
      expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
      expect(
        Precono.validate_with_registry(
          "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
        ),
      ).to be_empty
    end

    it "classifies diagnostics and redacts the internal path extension at a public sink" do
      diagnostic = described_class.diagnostic(
        code: "KALEIDL_PROFILE_INVALID",
        message: "bad profile",
        classification: "public",
        metadata: {
          "kaleidl.path" => "/srv/profiles/style.yaml",
          "kaleidl.instance" => "Style",
        },
      )
      expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
      redacted = Precono.redact(
        diagnostic,
        max_classification: "public",
        extensions: Kaleidl.precono_profile["extensions"],
      )
      expect(redacted.message).to eq("bad profile")
      expect(redacted.metadata["kaleidl.path"]).to eq("[redacted]")
      expect(redacted.metadata["kaleidl.instance"]).to eq("Style")
    end

    it "rejects an undeclared diagnostic code" do
      expect do
        described_class.diagnostic(code: "KALEIDL_NOPE", message: "x")
      end.to raise_error(ArgumentError, /undeclared/)
    end

    it "delivers emitted diagnostics to the configured handler" do
      described_class.with_handler(sink) do
        returned = described_class.emit(
          code: "KALEIDL_NO_PROFILE_ATTRIBUTE",
          message: "no profile attribute",
        )
        expect(sink.diagnostics).to eq([returned])
      end
    end

    it "keeps stderr warning output through the default handler" do
      expect do
        described_class.warn(
          code: "KALEIDL_NO_PROFILE_ATTRIBUTE",
          message: "kaleidl: keep stderr",
        )
      end.to output("kaleidl: keep stderr\n").to_stderr
    end
  end

  describe "profile lint diagnostics" do
    let(:smelly_profile) do
      Kaleidl.load_yaml(<<~YAML)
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
        - name: clause_labeller
          type: Labeller
          properties:
            id: clause_labeller
            context: {ref: DocContext}
            type: clause
            sequence: {ref: DecimalNumericSequence}
            template: [ref: ClauseTemplate]
        - name: dead_labeller
          type: Labeller
          properties: { id: dead, context: {ref: DocContext}, type: figure }
        - name: ClauseTemplate
          type: LabelTemplate
          properties: { pattern: "%n" }
      YAML
    end

    it "returns a Precono::Diagnostic per lint finding" do
      profile = Kaleidl.load_profile(
        File.join(VECTORS, "profiles", "vocab-label-style.yaml")
      )
      diagnostics = Kaleidl.lint_diagnostics(profile)

      expect(diagnostics).not_to be_empty
      expect(diagnostics).to all(be_a(Precono::Diagnostic))
      expect(diagnostics.map(&:code)).to include("KALEIDL_CONTEXT_WITHOUT_LABELLER")
      diagnostics.each do |diagnostic|
        expect(
          Precono.validate_with_registry(
            "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
          ),
        ).to be_empty
      end
    end

    it "classifies lint diagnostics, carries the instance, and fixes unreachable instances" do
      findings = Kaleidl.lint(smelly_profile)
      diagnostics = Kaleidl.lint_diagnostics(smelly_profile)

      expect(findings.map { |finding| finding["code"] })
        .to eq(%w[labeller_without_template unreachable_instance])
      expect(diagnostics.size).to eq(findings.size)
      expect(diagnostics.map(&:classification).uniq).to eq(["internal"])

      findings.each_with_index do |finding, index|
        diagnostic = diagnostics[index]
        expect(diagnostic.metadata["kaleidl.instance"]).to eq(finding["instance"])
        expect(Precono.validate("diagnostic", diagnostic.to_h)).to be_empty
        expect(
          Precono.validate_with_registry(
            "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
          ),
        ).to be_empty
        if finding["code"] == "unreachable_instance"
          edit = diagnostic.fix["edits"].first
          expect(diagnostic.fix["applicability"]).to eq("safe")
          expect(diagnostic.fix["edits"].size).to eq(1)
          expect(edit).not_to have_key("replacement")
          expect(edit["location"]).to eq({ "symbol" => "dead_labeller" })
        else
          expect(diagnostic.fix).to be_nil
        end
      end
    end

    it "projects the lint diagnostics to SARIF through Precono.to_sarif" do
      diagnostics = Kaleidl.lint_diagnostics(smelly_profile)
      sarif = Precono.to_sarif(diagnostics)
      run = sarif["runs"].first

      expect(sarif["version"]).to eq("2.1.0")
      expect(run["results"].length).to eq(diagnostics.length)
      expect(run["results"].map { |result| result["ruleId"] })
        .to eq(%w[KALEIDL_LABELLER_WITHOUT_TEMPLATE KALEIDL_UNREACHABLE_INSTANCE])
      expect(run["tool"]["driver"]["rules"].map { |rule| rule["id"] })
        .to include("KALEIDL_UNREACHABLE_INSTANCE")
    end
  end

  describe "document lint and label-error diagnostics" do
    it "declares the document-lint codes and the kaleidl.element extension" do
      profile = Kaleidl.precono_profile
      {
        "KALEIDL_MISSING_ELEMENT_ID" => "warning",
        "KALEIDL_DUPLICATE_ELEMENT_ID" => "error",
        "KALEIDL_SELF_TARGET" => "error",
        "KALEIDL_DANGLING_TARGET" => "error"
      }.each do |code, severity|
        entry = profile["codes"].fetch(code)
        expect(entry["source"]).to eq("kaleidl")
        expect(entry["default_severity"]).to eq(severity)
        expect(entry["summary"]).to be_a(String)
      end
      extension = profile["extensions"]["kaleidl.element"]
      expect(extension["type"]).to eq("string")
      expect(extension["applies_to"]).to eq(["Diagnostic"])
      expect(extension["classification"]).to eq("public")
      expect(Precono.validate_profile(profile)).to be_empty
    end

    it "declares the core error codes a label error can carry" do
      codes = Kaleidl.precono_profile["codes"]
      %w[KALEIDL_ERROR KALEIDL_PARSE_ERROR KALEIDL_RESOLUTION_ERROR
         KALEIDL_SEQUENCE_EXHAUSTED].each do |code|
        expect(codes.dig(code, "default_severity")).to eq("error")
      end
    end

    it "maps document-lint findings to public diagnostics with kaleidl.element metadata" do
      tree = Kaleidl::ContentElement.new(
        type: "document", id: "doc", children: [
          Kaleidl::ContentElement.new(type: "clause", id: "loop", target: "loop"),
          Kaleidl::ContentElement.new(type: "note", id: "")
        ]
      )
      findings = Kaleidl.lint_document(tree)
      diagnostics = Kaleidl.document_lint_diagnostics(findings)

      expect(diagnostics.map(&:code)).to eq(%w[KALEIDL_SELF_TARGET KALEIDL_MISSING_ELEMENT_ID])
      expect(diagnostics.map(&:classification)).to eq(%w[public public])
      expect(diagnostics[0].metadata).to eq("kaleidl.element" => "loop")
      expect(diagnostics[1].metadata).to be_nil
      diagnostics.each do |diagnostic|
        expect(
          Precono.validate_with_registry(
            "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
          ),
        ).to be_empty
      end
    end

    it "maps a LabelError to a valid public diagnostic carrying the element" do
      error = Kaleidl::LabelError.new(
        element: "r1", code: "KALEIDL_RESOLUTION_ERROR", message: "no target"
      )
      diagnostic = error.diagnostic

      expect(diagnostic.code).to eq("KALEIDL_RESOLUTION_ERROR")
      expect(diagnostic.severity).to eq("error")
      expect(diagnostic.classification).to eq("public")
      expect(diagnostic.metadata).to eq("kaleidl.element" => "r1")
      expect(
        Precono.validate_with_registry(
          "diagnostic", diagnostic.to_h, [Kaleidl.precono_profile]
        ),
      ).to be_empty
    end
  end

  describe "channel logging" do
    it "emits a LogEvent on the declared kaleidl.profile channel when loading a profile" do
      Kaleidl::Diagnostics.with_channel_handler(sink) do
        Kaleidl.load_profile(File.join(VECTORS, "profiles", "iso_iec_label_style.yaml"))
      end
      event = sink.events.last
      expect(event).to be_a(Precono::LogEvent)
      expect(event.channel).to eq("kaleidl.profile")
      expect(event.attributes["instances"]).to be > 0
      expect(event.classification).to eq("internal")
      expect(Precono.validate("log_event", event.to_h)).to be_empty
    end

    it "discards telemetry with the default NullHandler" do
      expect(
        Kaleidl::Diagnostics.log("kaleidl.profile", level: "info", message: "x"),
      ).to be_nil
    end

    it "rejects undeclared channels" do
      expect do
        Kaleidl::Diagnostics.log("kaleidl.nope", level: "info")
      end.to raise_error(ArgumentError, /undeclared channel/)
    end

    it "filters events below the channel's declared level" do
      Kaleidl::Diagnostics.with_channel_handler(sink) do
        expect(
          Kaleidl::Diagnostics.log("kaleidl.profile", level: "debug"),
        ).to be_nil
      end
      expect(sink.events).to be_empty
    end
  end
end
