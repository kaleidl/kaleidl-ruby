# frozen_string_literal: true

module Kaleidl
  # A loaded LADL profile: the loader's instance table wrapped in
  # {Instance} records, with the typed lookups and name listings the
  # fleet's runtimes and ports expose — the LabelStyle instance, the
  # per-base-class lookups (labeller, context, template, sequence,
  # element, label) and the four name listings.
  class Profile
    # The instances, in the profile's declaration order.
    attr_reader :instances

    def initialize(instances)
      @instances = instances.map do |entry|
        next entry if entry.is_a?(Instance)

        Instance.new(
          name: entry["name"] || entry[:name],
          type: entry["type"] || entry[:type],
          properties: entry["properties"] || entry[:properties] || {}
        )
      end
      @by_name = @instances.to_h { |instance| [instance.name, instance] }
    end

    # Builds a profile from the native loaders' Hash
    # (`{ "instances" => [ { "name", "type", "properties" }, ... ] }`).
    def self.from_native(hash)
      new(hash["instances"] || [])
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
