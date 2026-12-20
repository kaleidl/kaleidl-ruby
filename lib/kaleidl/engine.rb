# frozen_string_literal: true

module Kaleidl
  # The MN 112 labeling engine: a profile plus an optional
  # element-id → label-text table walks a content tree and assigns
  # each element its {Label}.
  class Engine
    # +profile+ is a {Kaleidl::Profile} (the loaders' return value); a
    # legacy loader Hash is still accepted natively; +labels+ the
    # optional element-id → label-text table (language selection, as in
    # the `-fr` vector runs).
    def initialize(profile, labels = {})
      @profile = profile
      @labels = labels || {}
      @labels_by_element_id = {}
    end

    # Walks +tree+ — a {ContentElement} tree (or a Hash with
    # `"id"`, `"type"`, `"context"`, optional `"number"`, `"children"`)
    # — and returns self; read the assignment through
    # {#labels_by_element_id}.
    def label(tree)
      @labels_by_element_id = Native::Engine.label(@profile, tree, @labels)
      self
    end

    # Element id → {Label} for the last {#label} run.
    def labels_by_element_id
      @labels_by_element_id
    end

    alias labels labels_by_element_id
  end
end
