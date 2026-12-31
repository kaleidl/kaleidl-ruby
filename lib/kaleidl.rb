# frozen_string_literal: true

module Kaleidl
  # Fleet scheme: the bare-name gem record continues from the pure-Ruby
  # reference's 0.1.x line; the magnus-backed native runtime began at
  # 0.1.9 and continues in lockstep with the fleet.
  autoload :VERSION, "kaleidl/version"

  # Per-Ractor storage for the default Context.
  autoload :RactorSupport, "kaleidl/ractor_support"

  # Precono integration: profile fragment, diagnostics and channel logging.
  autoload :Diagnostics, "kaleidl/diagnostics"

  # The operating state of a run: the sequence registry and the engine
  # builder. {Kaleidl.context} keeps the calling Ractor's default.
  autoload :Context, "kaleidl/context"

  # One element in the content tree — passed to {Kaleidl::Engine#label}.
  autoload :ContentElement, "kaleidl/content_element"

  # One instance of a loaded profile (name, type, properties).
  autoload :Instance, "kaleidl/instance"

  # A loaded LADL profile: the instance table with the typed lookups
  # and name listings.
  autoload :Profile, "kaleidl/profile"

  # One element's assigned label — {Kaleidl::Engine} resolves these.
  autoload :Label, "kaleidl/label"

  # The output of a labeling run: labels and anchors keyed by element id.
  autoload :Result, "kaleidl/result"

  # The JSON-LD projection of the label manifest
  # (kaleidl-label-manifest-jsonld/1).
  autoload :ManifestJsonld, "kaleidl/manifest_jsonld"

  # One element's failure in an error-tolerant labeling run
  # ({Kaleidl::Engine#label_report}).
  autoload :LabelError, "kaleidl/label_error"

  # The outcome of {Kaleidl::Engine#label_report}: the partial result and
  # the errors of the elements that failed.
  autoload :LabelReport, "kaleidl/label_report"

  # One document-lint finding — {Kaleidl.lint_document} returns these.
  autoload :DocumentFinding, "kaleidl/document_finding"

  # The MN 112 labeling engine: a profile walks a content tree and
  # assigns each element its label.
  autoload :Engine, "kaleidl/engine"

  # The convention profile library: the testsuite's ready-made
  # convention profiles (`kaleidl profile list`, `kaleidl init`).
  autoload :Conventions, "kaleidl/conventions"

  # The Metanorma flavor profile library: the testsuite's real flavor
  # profiles (`kaleidl profile list --flavors`, `kaleidl init --flavor`).
  autoload :Flavors, "kaleidl/flavors"

  # The `kaleidl` command line (exe/kaleidl).
  autoload :CLI, "kaleidl/cli"

  # The schema tag of the compiled-profile form (kaleidl/kaleidl-rs#86):
  # what {Kaleidl.profile_to_compiled} writes and
  # {Kaleidl.load_profile_compiled} accepts.
  COMPILED_PROFILE_SCHEMA = "kaleidl-profile-compiled/1"

  # The compiled magnus extension (Kaleidl::Native). All behavior lives
  # in the kaleidl-rs core it pins; this module converts Ruby ⇄ the
  # core's data model.
  #
  # Two layouts carry it: platform gems vendor one prebuilt cdylib per
  # Ruby ABI under lib/kaleidl/<x.y>/ (the rake-compiler content-
  # addressable cross-gem layout), while the source gem's compile-on-
  # install drops it flat as lib/kaleidl/kaleidl_ruby.<so|bundle>. Try
  # the ABI path first, then the flat one (the parsanol-ruby native_load!
  # pattern). There is no pure-Ruby fallback — the native engine IS the
  # runtime — so name the missing piece when neither resolves.
  begin
    ruby_abi = RUBY_VERSION.split(".").take(2).join(".")
    require File.expand_path("kaleidl/#{ruby_abi}/kaleidl_ruby", __dir__)
  rescue LoadError
    begin
      require File.expand_path("kaleidl/kaleidl_ruby", __dir__)
    rescue LoadError
      raise LoadError,
            "kaleidl: no native extension for Ruby #{RUBY_VERSION} " \
            "(no prebuilt lib/kaleidl/#{ruby_abi}/kaleidl_ruby and no " \
            "compiled lib/kaleidl/kaleidl_ruby — install the gem for " \
            "your platform, or a supported Ruby 3.2-4.1)"
    end
  end

  class << self
    # The calling Ractor's default {Kaleidl::Context}: created on first
    # use and kept in that Ractor's own storage, so no context state
    # crosses a Ractor boundary. The module-level operations below
    # delegate here; pass an explicit `context:` to use another
    # {Kaleidl::Context}.
    def context
      RactorSupport.fetch(:context) { Context.new }
    end

    # Loads a profile from a file path (`.yaml`/`.yml` parse as YAML,
    # anything else as the LML realization) → {Kaleidl::Profile}.
    def load_profile(path, context: nil)
      (context || self.context).load_profile(path)
    end

    # Parses a YAML profile source string → {Kaleidl::Profile}.
    def load_yaml(source, context: nil)
      (context || self.context).load_yaml(source)
    end

    # Parses an LML profile source string → {Kaleidl::Profile}.
    def load_lml(source, context: nil)
      (context || self.context).load_lml(source)
    end

    # Compiles +profile+ into the cache form: a compact JSON envelope the
    # core reads without the grammar — the LML parse is the slowest phase
    # of a cold run (the core's `bench` bin measures a compiled load
    # about 100× faster). A frozen String carrying the core's bytes, so
    # the same file loads in every runtime.
    def profile_to_compiled(profile)
      Native.profile_to_compiled(profile).freeze
    end

    # Loads a compiled profile (the inverse of {profile_to_compiled}) →
    # {Kaleidl::Profile}. Refuses a foreign schema tag and anything the
    # loaders refuse — a duplicate instance name, an unresolved `{ref:}`
    # — so a stale or hand-edited cache never labels differently from
    # its source.
    def load_profile_compiled(source)
      Native.load_profile_compiled(source)
    end

    # Lints a loaded profile (kaleidl/kaleidl-rs#101): the findings a
    # reviewer wants before a profile ships, as an Array of Hashes —
    # +code+ (+unreachable_instance+, +context_without_labeller+,
    # +labeller_without_template+, +duplicate_labeller_id+,
    # +sequence_shadows_builtin+), +severity+ ("error" or "warning"),
    # +instance+ (the instance name, or nil) and +message+ — most severe
    # first. Computed from the profile alone; no document is needed.
    def lint(profile)
      Native.lint(profile)
    end

    # The lint findings of {#lint} as Precono::Diagnostic values, one per
    # finding: the finding code maps to a KALEIDL_* profile code, and the
    # finding's instance is carried as the kaleidl.instance metadata.
    def lint_diagnostics(profile)
      Diagnostics.lint_diagnostics(lint(profile))
    end

    # Document lint (kaleidl/kaleidl-rs#136): structural findings over a
    # content tree alone — no profile needed — as an Array of
    # {Kaleidl::DocumentFinding} values in depth-first pre-order: +code+
    # (+missing_element_id+, +duplicate_element_id+, +self_target+,
    # +dangling_target+), +severity+ ("error" or "warning"), +element+
    # (the element id, nil when the finding names none) and +message+.
    # Per element the findings come in that fixed order.
    def lint_document(tree)
      Native.lint_document(tree).map do |finding|
        DocumentFinding.new(
          code: finding["code"], severity: finding["severity"],
          element: finding["element"], message: finding["message"]
        )
      end.freeze
    end

    # The document-lint findings of {#lint_document} as
    # Precono::Diagnostic values, one per finding: the finding code maps
    # to its KALEIDL_* profile code, its severity and message are the
    # finding's, and its element id is carried as the kaleidl.element
    # metadata when present.
    def document_lint_diagnostics(findings)
      Diagnostics.document_lint_diagnostics(findings)
    end

    # The Precono::Diagnostic for one {Kaleidl::LabelError} of a
    # {Kaleidl::Engine#label_report} run.
    def label_error_diagnostic(error)
      Diagnostics.label_error_diagnostic(error)
    end

    # The Precono::Diagnostic values for an Array of
    # {Kaleidl::LabelError}s.
    def label_error_diagnostics(errors)
      Diagnostics.label_error_diagnostics(errors)
    end

    # Precono provider API: the frozen kaleidl profile fragment and its
    # declared channels. A host aggregates them into a Precono::Registry.
    def precono_profile
      Diagnostics.profile
    end

    def precono_channels
      Diagnostics.channels
    end

    # Evaluates a sequence model at a 1-based +position+; +sequence+ is
    # a sequence name (resolved through +lookup+, the context's
    # registered specs, then the builtin MN 112 registry) or a spec
    # Hash.
    def sequence_value(sequence, position, lookup = nil, context: nil)
      (context || self.context).sequence_value(sequence, position, lookup)
    end

    # The sequence spec Hash for +name+ in the context's registry or
    # the builtin MN 112 declarations, or nil.
    def lookup_sequence(name, context: nil)
      (context || self.context).lookup_sequence(name)
    end

    # The runtime version (extension crate == gem version).
    def version(context: nil)
      (context || self.context).version
    end

    # Resolves the autoload tree in the calling (main) Ractor: a worker
    # Ractor's first call must touch only loaded code (Ruby < 4.0 cannot
    # require or autoload inside a non-main Ractor). Called at load;
    # idempotent.
    def warm!
      VERSION
      [RactorSupport, Context, ContentElement, Instance, Profile, Label,
       Result, ManifestJsonld, LabelError, LabelReport, DocumentFinding,
       Engine].each(&:name)
      Diagnostics.warm!
      self
    end
  end
end

Kaleidl.warm!
