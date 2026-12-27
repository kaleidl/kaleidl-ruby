# frozen_string_literal: true

module Kaleidl
  # A loaded LADL profile: the loader's instance table wrapped in
  # {Instance} records, with the typed lookups and name listings the
  # fleet's runtimes and ports expose — the LabelStyle instance, the
  # per-base-class lookups (labeller, context, template, sequence,
  # element, label) and the four name listings. A profile is loaded
  # data and a read-only value: frozen and Ractor-shareable, so load it
  # once and hand the same object to every worker.
  class Profile
    # The instances, in the profile's declaration order (a frozen Array
    # of frozen {Instance} records).
    attr_reader :instances

    def initialize(instances)
      @instances = instances.to_a.dup.freeze
      @by_name = @instances.to_h { |instance| [instance.name, instance] }.freeze
      freeze
    end

    # The instance named +name+, or nil.
    def instance(name)
      @by_name[name.to_s]
    end

    # The profile's LabelStyle instance.
    def style
      @instances.find { |candidate| candidate.type == "LabelStyle" }
    end

    def labeller(name)
      typed(name, "Labeller")
    end

    # The labeller instance carrying the given model id (the +id+
    # property), or nil.
    def labeller_by_id(id)
      @instances.find do |candidate|
        candidate.type == "Labeller" && candidate.properties["id"] == id
      end
    end

    def context(name)
      typed(name, "LabelContext")
    end

    def template(name)
      typed(name, "LabelTemplate")
    end

    def sequence(name)
      typed(name, "NumericSequence", "CharacterSequence")
    end

    def element(name)
      typed(name, "ContentElement")
    end

    def label(name)
      typed(name, "Label")
    end

    def labeller_names
      names_of("Labeller")
    end

    def context_names
      names_of("LabelContext")
    end

    def template_names
      names_of("LabelTemplate")
    end

    def sequence_names
      names_of("NumericSequence", "CharacterSequence")
    end

    # The profile as a canonical LML document (the inverse of
    # {Kaleidl.load_lml}): `instance Name < Type { ... }` headers,
    # `ref:(Name)` references, quoted strings and prose definitions —
    # the same writer the pure-Ruby reference exposes as
    # The lint findings of this profile ({Kaleidl.lint}).
    def lint
      Kaleidl.lint(self)
    end

    # {Kaleidl::Profile#to_lml}. A frozen String.
    def to_lml
      Native.profile_to_lml(self).freeze
    end

    # The compiled-profile form (kaleidl/kaleidl-rs#86): the cache
    # {Kaleidl.load_profile_compiled} reads without the grammar. A frozen
    # String carrying the core's bytes.
    def to_compiled
      Native.profile_to_compiled(self).freeze
    end

    # The loader Hash form (`{ "instances" => [...] }`) — what the
    # native engine consumes.
    def to_h
      { "instances" => @instances.map(&:to_h) }
    end

    def ==(other)
      other.is_a?(Profile) && to_h == other.to_h
    end
    alias eql? ==

    def hash
      to_h.hash
    end

    private

    def typed(name, *types)
      found = instance(name)
      found if found && types.include?(found.type)
    end

    def names_of(*types)
      @instances.select { |candidate| types.include?(candidate.type) }.map(&:name)
    end
  end
end
