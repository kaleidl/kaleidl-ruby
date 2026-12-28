# frozen_string_literal: true

module Kaleidl
  class ContentElement
    include Enumerable

    attr_accessor :id, :type, :context, :definition, :number, :target, :children

    def initialize(type:, id: "", context: nil, label_context: nil,
                   definition: nil, number: nil, target: nil, children: [])
      @id = id.to_s
      @type = type.to_s
      @context = context.nil? ? label_context : context
      @definition = definition
      @number = number
      @target = target
      @children = Array(children)
    end

    alias label_context context
    alias label_context= context=

    def add_child(child)
      @children << child
      child
    end

    def each(&block)
      return enum_for(:each) unless block_given?

      yield self
      @children.each { |child| child.each(&block) }
      self
    end
  end
end
