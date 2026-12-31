# frozen_string_literal: true

module Kaleidl
  # The MN 112 labeling engine: a profile plus an optional
  # element-id → label-text table walks a content tree and assigns
  # each element its {Label}.
  class Engine
    # The {Kaleidl::Context} this engine belongs to.
    attr_reader :context

    # +profile+ is a {Kaleidl::Profile} (the loaders' return value); a
    # legacy loader Hash is still accepted natively; +labels+ the
    # optional element-id → label-text table (language selection, as in
    # the `-fr` vector runs); +context+ the {Kaleidl::Context} the
    # engine belongs to (defaults to {Kaleidl.context}).
    def initialize(profile, labels = {}, context: nil)
      @context = context || Kaleidl.context
      @profile = profile
      @labels = labels || {}
      @labels_by_element_id = {}
      @anchors_by_element_id = {}
      @session = nil
    end

    # Walks +tree+ — a {ContentElement} tree (or a Hash with
    # `"id"`, `"type"`, `"context"`, optional `"number"`, `"children"`)
    # — and returns self; read the assignment through
    # {#labels_by_element_id} and {#anchors_by_element_id}. The labeled
    # tree stays with the engine, so {#relabel} can edit the labeling
    # afterwards.
    def label(tree)
      @session = Native::Session.new(@profile, tree, @labels)
      @labels_by_element_id = RactorSupport.deep_freeze(@session.labels_by_element_id)
      @anchors_by_element_id = RactorSupport.deep_freeze(@session.anchors_by_element_id)
      self
    end

    # Labels +tree+ without failing the whole run on a per-element error
    # (kaleidl/kaleidl-rs#136) and returns a {Kaleidl::LabelReport}: the
    # partial {Kaleidl::Result} of the elements that rendered
    # (+labels_by_element_id+, +anchors_by_element_id+), and the
    # {Kaleidl::LabelError}s of the elements that failed in
    # document/plan order. A planning failure yields an empty result and
    # one element-less error; with no errors the result equals
    # {#label}'s. The engine's {#labels_by_element_id} and
    # {#anchors_by_element_id} reflect the report's result; {#relabel}
    # requires a completed {#label}.
    def label_report(tree)
      report = Native::Engine.label_report(@profile, tree, @labels)
      @session = nil
      @labels_by_element_id = RactorSupport.deep_freeze(report["labels"])
      @anchors_by_element_id = RactorSupport.deep_freeze(report["anchors"])
      errors = report["errors"].map do |error|
        LabelError.new(
          element: error["element"], code: error["code"],
          message: error["message"]
        )
      end
      LabelReport.new(
        result: Result.new(@labels_by_element_id, @anchors_by_element_id),
        errors: errors,
      )
    end

    # Re-labels one replaced subtree from the last {#label} (or
    # {#relabel}) — the core's incremental relabel
    # (kaleidl/kaleidl-rs#91). +path+ is the child-index path of the
    # replaced element from the tree root (`[1, 0]` is the first child
    # of the root's second child) and +subtree+ its new content, in the
    # {#label} tree shape. The rest of the tree is not walked again: the
    # subtree is planned from the counters as they stood at its entry,
    # the counters are replayed over the entries after it, and only the
    # labels that moved are rendered again — the result is the same as a
    # full {#label} of the edited tree, anchors included. Returns self.
    def relabel(path, subtree)
      unless @session
        raise Kaleidl::Error, "relabel requires a completed label()"
      end

      @session.relabel(path, subtree)
      @labels_by_element_id = RactorSupport.deep_freeze(@session.labels_by_element_id)
      @anchors_by_element_id = RactorSupport.deep_freeze(@session.anchors_by_element_id)
      self
    end

    # Element id → {Label} for the last {#label} (or {#relabel}) run: a
    # frozen Hash of frozen labels, Ractor-shareable read-only content.
    def labels_by_element_id
      @labels_by_element_id
    end

    alias labels labels_by_element_id

    # Element id → anchor for the last {#label} (or {#relabel}) run: a
    # frozen Hash of frozen Strings, Ractor-shareable read-only content.
    # Elements without a non-empty id, without an anchor or unlabeled are
    # omitted.
    def anchors_by_element_id
      @anchors_by_element_id
    end
  end
end
