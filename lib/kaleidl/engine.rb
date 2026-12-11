# frozen_string_literal: true

module Kaleidl
  # The MN 112 labeling engine: a profile (the Hash the loaders return)
  # plus an optional element-id → label-text table walks a content tree
  # and assigns each element its {Label}.
  class Engine
    # +profile+ is the loader's instance Hash; +labels+ the optional
    # element-id → label-text table (language selection, as in the
    # `-fr` vector runs).
    def initialize(profile, labels = {})
      @profile = profile
      @labels = labels || {}
      @labels_by_element_id = {}
    end

    # Walks +tree+ — `{ "id" =>, "type" =>, "context" =>, "children" => [] }`,
    # where an element may also carry `"number"`: an explicit sequence
    # value (an author's "3bis") that takes no counter position
    # — and returns self; read the assignment through
    # {#labels_by_element_id}.
    def label(tree)
      native = Native::Engine.label(@profile, tree, @labels)
      @labels_by_element_id = native.each_with_object({}) do |(id, fields), out|
        out[id] = Label.new(
          value: fields["value"],
          reference: fields["reference"],
          hierarchical: fields["hierarchical"],
          sequence_value: fields["sequence_value"],
          position: fields["position"],
          labeller_id: fields["labeller_id"]
        )
      end
      self
    end

    # Element id → {Label} for the last {#label} run.
    def labels_by_element_id
      @labels_by_element_id
    end

    alias labels labels_by_element_id
  end
end
