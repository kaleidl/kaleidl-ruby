# frozen_string_literal: true

module Kaleidl
  # Fleet scheme: the bare-name gem record continues from the pure-Ruby
  # reference's 0.1.x line; the magnus-backed native runtime began at
  # 0.1.9 and continues in lockstep with the fleet.
  autoload :VERSION, "kaleidl/version"

  # One element in the content tree — passed to {Kaleidl::Engine#label}.
  autoload :ContentElement, "kaleidl/content_element"

  # One instance of a loaded profile (name, type, properties).
  autoload :Instance, "kaleidl/instance"

  # A loaded LADL profile: the instance table with the typed lookups
  # and name listings.
  autoload :Profile, "kaleidl/profile"

  # One element's assigned label — {Kaleidl::Engine} resolves these.
  autoload :Label, "kaleidl/label"

  # The MN 112 labeling engine: a profile walks a content tree and
  # assigns each element its label.
  autoload :Engine, "kaleidl/engine"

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
            "your platform, or a supported Ruby 3.2-4.0)"
    end
  end

  class << self
    # Loads a profile from a file path (`.yaml`/`.yml` parse as YAML,
    # anything else as the LML realization) → {Kaleidl::Profile}.
    def load_profile(path)
      Profile.from_native(Native.load_profile(path.to_s))
    end

    # Parses a YAML profile source string → {Kaleidl::Profile}.
    def load_yaml(source)
      Profile.from_native(Native.load_yaml(source.to_s))
    end

    # Parses an LML profile source string → {Kaleidl::Profile}.
    def load_lml(source)
      Profile.from_native(Native.load_lml(source.to_s))
    end

    # Evaluates a sequence model at a 1-based +position+; +sequence+ is
    # a registry name or a spec Hash, +lookup+ an optional
    # name → spec Hash map consulted before the builtin MN 112 registry.
    def sequence_value(sequence, position, lookup = nil)
      Native.sequence_value(sequence, position, lookup)
    end

    # The builtin MN 112 sequence spec Hash for +name+, or nil.
    def lookup_sequence(name)
      Native.lookup_sequence(name.to_s)
    end

    # The runtime version (extension crate == gem version).
    def version
      Native.version
    end
  end
end
