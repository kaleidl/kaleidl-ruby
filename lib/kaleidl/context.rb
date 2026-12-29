# frozen_string_literal: true

module Kaleidl
  # The operating state of one kaleidl run: the sequence registry — the
  # core's built-in MN 112 declarations plus the specs registered into
  # this Context — and the engine builder that reads it.
  #
  # A Context is complete on its own and can be created and used inside
  # any Ractor. {Kaleidl.context} keeps the calling Ractor's default
  # Context; the module-level API delegates to it and accepts an
  # explicit `context:` to use another one. Contexts are independent:
  # nothing registered in one is visible in another, and a Context is
  # not shared across Ractors unless the host makes it shareable
  # (`Ractor.make_shareable(context)` freezes the registry read-only).
  #
  # The gem holds no other module-level state: the loaders, sequence
  # evaluation and the native engine are pure functions of their
  # arguments, and the built-in MN 112 tables are read-only declarations
  # of the compiled extension. Every value a Context returns — profiles,
  # sequence specs, rendered sequence values, the LML document, the
  # version — is frozen, Ractor-shareable read-only content.
  class Context
    # Creates an empty Context: the built-in MN 112 sequences resolve
    # on demand from the core's declarations, the registry itself
    # starts empty.
    def initialize
      @sequences = {}
    end

    # Registers a sequence spec under +name+ in this Context and returns
    # self. +spec+ has the shape {#lookup_sequence} returns — `"type"`
    # and `"properties"`, optionally `"name"` (keys are normalized to
    # strings); it is copied and deep-frozen, so the Context owns its
    # registry. A registered name resolves before the built-in
    # declarations in {#lookup_sequence} and {#sequence_value}.
    def register_sequence(name, spec)
      @sequences[name.to_s] = RactorSupport.deep_freeze_copy(spec)
      self
    end

    # The names registered in this Context (the built-in MN 112
    # declarations resolve on demand beside them).
    def registered_sequence_names
      @sequences.keys
    end

    # The sequence spec for +name+: a spec registered in this Context,
    # else the built-in MN 112 declaration, else nil — a frozen,
    # Ractor-shareable Hash either way.
    def lookup_sequence(name)
      name = name.to_s
      @sequences[name] || RactorSupport.deep_freeze(Native.lookup_sequence(name))
    end

    # Evaluates a sequence at a 1-based +position+ and returns the frozen
    # value String. +sequence+ is a sequence name String or a spec Hash;
    # a name resolves through the explicit +lookup+ map (name → spec),
    # then this Context's registered specs, then the built-in MN 112
    # declarations.
    def sequence_value(sequence, position, lookup = nil)
      Native.sequence_value(sequence, position, merged_lookup(lookup)).freeze
    end

    # Loads a profile from a file path (`.yaml`/`.yml` parse as YAML,
    # anything else as the LML realization) → {Kaleidl::Profile}.
    def load_profile(path)
      profile = Native.load_profile(path.to_s)
      Diagnostics.log(
        "kaleidl.profile",
        level: "info",
        message: "Loaded profile",
        attributes: { "path" => path.to_s, "instances" => profile.instances.size },
      )
      profile
    end

    # Parses a YAML profile source string → {Kaleidl::Profile}.
    def load_yaml(source)
      Native.load_yaml(source.to_s)
    end

    # Parses an LML profile source string → {Kaleidl::Profile}.
    def load_lml(source)
      Native.load_lml(source.to_s)
    end

    # The canonical LML document for +profile+ (the inverse of
    # {#load_lml}), a frozen String.
    def profile_to_lml(profile)
      Native.profile_to_lml(profile).freeze
    end

    # An {Engine} over +profile+ with the optional element-id →
    # label-text +labels+ table, bound to this Context.
    def engine(profile, labels = {})
      Engine.new(profile, labels, context: self)
    end

    # The runtime version, a frozen String.
    def version
      Native.version.freeze
    end

    # Empties this Context's registered sequence registry and returns
    # self (the built-in MN 112 declarations are unaffected).
    def clear
      @sequences.clear
      self
    end

    private

    # The lookup map handed to the native evaluator: the Context's
    # registered specs, with an explicit +lookup+ map taking precedence
    # over them (nil when neither has entries).
    def merged_lookup(lookup)
      return(@sequences.empty? ? nil : @sequences) if lookup.nil?

      explicit = lookup.to_h { |key, spec| [key.to_s, spec] }
      return explicit if @sequences.empty?

      @sequences.merge(explicit)
    end
  end
end
