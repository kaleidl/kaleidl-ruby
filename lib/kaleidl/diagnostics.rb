# frozen_string_literal: true

require "json"
require "precono"
require_relative "diagnostics/null_handler"
require_relative "diagnostics/stderr_handler"
require_relative "diagnostics/channel_logger"

module Kaleidl
  # Precono integration for Kaleidl: the kaleidl profile fragment, its
  # declared channels, diagnostic emission and per-Ractor channel logging.
  #
  # Libraries never print directly. A warning becomes a Precono::Diagnostic
  # delivered to the current handler; the default StderrHandler writes the
  # message to $stderr, preserving the historical warning output. Telemetry
  # goes through a declared channel (e.g. "kaleidl.profile") to the current
  # Ractor's ChannelLogger, whose default NullHandler discards events. A host
  # replaces either handler through the provider API (handler= /
  # channel_handler=, or the scoped with_handler / with_channel_handler).
  module Diagnostics
    SOURCE = "kaleidl"

    # The classification label kaleidl diagnostics carry (Precono schema
    # 0.3.0): profile analysis output names instances of the profile under
    # inspection and may carry host-local profile paths, so it is internal
    # — not for redistribution by default.
    CLASSIFICATION = "internal"

    # The classification of a diagnostic that names no profile state:
    # document-lint findings and label errors name content element ids,
    # which are public document data.
    PUBLIC_CLASSIFICATION = "public"

    PROFILE = Precono::DeepFreeze.call(
      JSON.parse(
        File.read(File.expand_path("diagnostics/profile.json", __dir__)),
      ),
    )

    # The profile lint code to the kaleidl profile diagnostic code.
    LINT_CODES = {
      "unreachable_instance" => "KALEIDL_UNREACHABLE_INSTANCE",
      "context_without_labeller" => "KALEIDL_CONTEXT_WITHOUT_LABELLER",
      "labeller_without_template" => "KALEIDL_LABELLER_WITHOUT_TEMPLATE",
      "duplicate_labeller_id" => "KALEIDL_DUPLICATE_LABELLER_ID",
      "sequence_shadows_builtin" => "KALEIDL_SEQUENCE_SHADOWS_BUILTIN",
    }.freeze

    # The document lint check code to the kaleidl profile diagnostic code
    # (kaleidl/kaleidl-rs#136).
    DOCUMENT_LINT_CODES = {
      "missing_element_id" => "KALEIDL_MISSING_ELEMENT_ID",
      "duplicate_element_id" => "KALEIDL_DUPLICATE_ELEMENT_ID",
      "self_target" => "KALEIDL_SELF_TARGET",
      "dangling_target" => "KALEIDL_DANGLING_TARGET",
    }.freeze

    class << self
      # ---- Provider API --------------------------------------------------

      # The frozen profile fragment declared in precono-schema/profiles/kaleidl.json.
      def profile
        PROFILE
      end

      # The channels declared by the profile.
      def channels
        PROFILE["channels"]
      end

      # ---- Diagnostic sink (host configurable, per Ractor) ----------------

      # The current Ractor's diagnostic handler. Defaults to StderrHandler,
      # which keeps the historical warning output on $stderr.
      def handler
        state[:handler] || StderrHandler.instance
      end

      # Install the current Ractor's diagnostic handler.
      def handler=(sink)
        state[:handler] = sink
        sink
      end

      # Run the block with +sink+ as the current Ractor's diagnostic handler.
      def with_handler(sink)
        previous = handler
        self.handler = sink
        yield sink
      ensure
        self.handler = previous
      end

      # ---- Channel logger (per Ractor, NullHandler default) --------------

      # The current Ractor's channel event handler. Defaults to NullHandler.
      def channel_handler
        state[:channel_handler] || NullHandler.instance
      end

      # Install the current Ractor's channel event handler.
      def channel_handler=(sink)
        state[:channel_handler] = sink
        state[:channel_logger] = nil
        sink
      end

      # Run the block with +sink+ as the current Ractor's channel handler.
      def with_channel_handler(sink)
        previous = channel_handler
        self.channel_handler = sink
        yield sink
      ensure
        self.channel_handler = previous
      end

      # The current Ractor's channel logger, materialised from the frozen
      # profile and the Ractor's channel handler.
      def channel_logger
        cached = state[:channel_logger]
        return cached if cached

        logger = ChannelLogger.new(profile: PROFILE, handler: channel_handler)
        state[:channel_logger] = logger
        logger
      end

      # ---- Emit ----------------------------------------------------------

      # Build a validated Precono::Diagnostic for a code declared by the
      # kaleidl profile. Diagnostics carry the library's classification
      # (internal) unless a caller passes its own.
      def diagnostic(code:, message:, **options)
        entry = code_entry(code)
        Precono::Diagnostic.new(
          code: code,
          severity: options.delete(:severity) ||
            entry["default_severity"] || "warning",
          message: message,
          source: SOURCE,
          classification: options.delete(:classification) || CLASSIFICATION,
          **options,
        )
      end

      # Build a diagnostic and deliver it to the current handler. Returns
      # the diagnostic value.
      def emit(code:, message:, **options)
        record = diagnostic(code: code, message: message, **options)
        handler.emit_diagnostic(record)
        record
      end

      # Emit a warning diagnostic (severity "warning").
      def warn(code:, message:, **options)
        emit(code: code, message: message, severity: "warning", **options)
      end

      # Build Precono::Diagnostic values for the profile lint findings of
      # {Kaleidl.lint}: each finding's code maps to a KALEIDL_* profile code,
      # its severity is the finding's severity and its instance is carried as
      # the kaleidl.instance metadata extension. An unreachable_instance
      # finding carries a Precono fix — a safe deletion whose abstract
      # Location names the instance by symbol.
      def lint_diagnostics(findings)
        Array(findings).map do |finding|
          instance = finding["instance"]
          metadata = instance.nil? ? nil : { "kaleidl.instance" => instance.to_s }
          diagnostic(
            code: LINT_CODES.fetch(finding["code"]),
            severity: finding["severity"],
            message: finding["message"],
            metadata: metadata,
            fix: fix_for(finding),
          )
        end
      end

      # Build Precono::Diagnostic values for the document-lint findings of
      # {Kaleidl.lint_document}: each finding's code maps to its KALEIDL_*
      # profile code, its severity and message are the finding's, and its
      # element id is carried as the kaleidl.element metadata extension
      # when present. Findings name content elements, not profile state,
      # so the diagnostics are public.
      def document_lint_diagnostics(findings)
        Array(findings).map { |finding| document_lint_diagnostic(finding) }
      end

      # The Precono::Diagnostic for one document-lint finding
      # ({#document_lint_diagnostics}).
      def document_lint_diagnostic(finding)
        element = finding.element
        metadata = element.nil? ? nil : { "kaleidl.element" => element.to_s }
        diagnostic(
          code: DOCUMENT_LINT_CODES.fetch(finding.code, "KALEIDL_ERROR"),
          severity: finding.severity,
          message: finding.message,
          metadata: metadata,
          classification: PUBLIC_CLASSIFICATION,
        )
      end

      # The Precono::Diagnostic for one {Kaleidl::LabelError} of a
      # {Kaleidl::Engine#label_report} run: its code, severity "error",
      # its message, and the element id carried as the kaleidl.element
      # metadata extension when the failure names one.
      def label_error_diagnostic(error)
        element = error.element
        metadata = element.nil? ? nil : { "kaleidl.element" => element.to_s }
        diagnostic(
          code: error.code,
          severity: "error",
          message: error.message.to_s,
          metadata: metadata,
          classification: PUBLIC_CLASSIFICATION,
        )
      end

      # Build Precono::Diagnostic values for an Array of
      # {Kaleidl::LabelError}s, in order.
      def label_error_diagnostics(errors)
        Array(errors).map { |error| label_error_diagnostic(error) }
      end

      # Emit a telemetry event on a declared channel through the current
      # Ractor's channel logger. Returns the Precono::LogEvent, or nil when
      # the event is filtered or the handler is NullHandler.
      def log(channel, level: "info", message: nil, attributes: nil,
              correlation_id: nil)
        channel_logger.log(
          channel,
          level: level,
          message: message,
          attributes: attributes,
          correlation_id: correlation_id,
        )
      end

      # Resolve the Precono classes this module uses so a non-main Ractor on
      # Ruby < 3.4 never has to require or autoload them.
      def warm!
        [Precono::Diagnostic, Precono::Location, Precono::LogEvent,
         Precono::Validator].each(&:name)
        handler
        channel_logger
        self
      end

      private

      # The precono fix for a lint finding: an unreachable instance can be
      # deleted safely, and the edit is anchored at an abstract Location
      # naming the instance by symbol. nil when no machine-applicable
      # remedy exists.
      def fix_for(finding)
        return nil unless finding["code"] == "unreachable_instance"

        instance = finding["instance"]
        return nil if instance.nil?

        location = Precono::Location.new(symbol: instance.to_s)
        {
          "applicability" => "safe",
          "rationale" => "Delete unreachable instance #{instance.to_s.inspect} from the profile.",
          "edits" => [{ "location" => location.to_h }],
        }
      end

      def code_entry(code)
        entry = PROFILE["codes"][code]
        unless entry
          raise ArgumentError,
                "undeclared kaleidl diagnostic code: #{code.inspect}"
        end

        entry
      end

      # The per-Ractor state bag, kept in Kaleidl's Ractor-local storage.
      def state
        RactorSupport.fetch(Diagnostics) do
          { handler: nil, channel_handler: nil, channel_logger: nil }
        end
      end
    end
  end
end

Kaleidl::Diagnostics.warm!
