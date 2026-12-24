# frozen_string_literal: true

module Kaleidl
  # One instance of a loaded profile — a LabelStyle, LabelContext,
  # Labeller, LabelTemplate, NumericSequence, CharacterSequence,
  # ContentElement or Label — with its declared +name+, its +type+ (the
  # base class) and its +properties+. A record is a read-only value:
  # frozen and Ractor-shareable, with +properties+ a deep-frozen copy
  # (String keys) the record owns.
  class Instance
    attr_reader :name, :type, :properties

    def initialize(name:, type:, properties: {})
      @name = name.to_s.dup.freeze
      @type = type.to_s.dup.freeze
      @properties = RactorSupport.deep_freeze_copy(properties || {})
      freeze
    end

    # The referenced name of property +key+: a `{"ref" => Name}`
    # reference unwraps to +Name+, a bare value stays as it is, nil when
    # the property is absent.
    def ref(key)
      value = @properties[key]
      value.is_a?(Hash) ? value["ref"] : value
    end

    # The referenced names of a list property (e.g. a labeller's
    # +template+ or +global_template+); a single reference is a
    # one-element list.
    def refs(key)
      value = @properties[key]
      return [] if value.nil?

      values = value.is_a?(Array) ? value : [value]
      values.map { |item| item.is_a?(Hash) ? item["ref"] : item }
    end

    def to_h
      { "name" => name, "type" => type, "properties" => properties }
    end

    def ==(other)
      other.is_a?(Instance) && to_h == other.to_h
    end
    alias eql? ==

    def hash
      to_h.hash
    end
  end
end
