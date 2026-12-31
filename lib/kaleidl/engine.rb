# frozen_string_literal: true

require "json"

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
      @tree_snapshot = nil
    end

    # Walks +tree+ — a {ContentElement} tree (or a Hash with
    # `"id"`, `"type"`, `"context"`, optional `"number"`, `"children"`)
    # — and returns self; read the assignment through
    # {#labels_by_element_id} and {#anchors_by_element_id}, keyed in
    # document order. The labeled tree stays with the engine, so
    # {#relabel} can edit the labeling afterwards.
    def label(tree)
      @session = Native::Session.new(@profile, tree, @labels)
      @tree_snapshot = snapshot_tree(tree)
      refresh_result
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
    # {#anchors_by_element_id} reflect the report's result (in document
    # order); {#relabel} requires a completed {#label}.
    def label_report(tree)
      report = Native::Engine.label_report(@profile, tree, @labels)
      @session = nil
      @tree_snapshot = nil
      snapshot = snapshot_tree(tree)
      @labels_by_element_id = RactorSupport.deep_freeze(
        order_by_document(report["labels"], snapshot)
      )
      @anchors_by_element_id = RactorSupport.deep_freeze(
        order_by_document(report["anchors"], snapshot)
      )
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
      @tree_snapshot = splice_snapshot(@tree_snapshot, path, subtree)
      refresh_result
      self
    end

    # Element id → {Label} for the last {#label} (or {#relabel}) run: a
    # frozen Hash of frozen labels in document order, Ractor-shareable
    # read-only content.
    def labels_by_element_id
      @labels_by_element_id
    end

    alias labels labels_by_element_id

    # Element id → anchor for the last {#label} (or {#relabel}) run: a
    # frozen Hash of frozen Strings in document order, Ractor-shareable
    # read-only content. Elements without a non-empty id, without an
    # anchor or unlabeled are omitted.
    def anchors_by_element_id
      @anchors_by_element_id
    end

    # The label manifest of the last {#label}, {#relabel} or
    # {#label_report} run ({Result#manifest}): every labeled element's
    # full {Label#manifest} record keyed by element id, in document
    # order — the provenance behind each label, not only its two
    # rendered forms. Elements without a non-empty id are omitted; a
    # repeated id keeps its first position and takes the last label.
    # A frozen Hash of frozen records, Ractor-shareable read-only
    # content; empty before any run.
    def manifest
      RactorSupport.deep_freeze(
        @labels_by_element_id.to_h { |id, label| [id, label.manifest] }
      )
    end

    # The label manifest as pretty-printed JSON with a trailing newline
    # ({Result#manifest_json}), frozen; "{}\n" before any run (and for
    # any empty manifest on every Ruby version, since
    # JSON.pretty_generate({}) differs before Ruby 3.4).
    def manifest_json
      data = manifest
      data.empty? ? "{}\n" : "#{JSON.pretty_generate(data)}\n".freeze
    end

    # The label manifest of the last {#label}, {#relabel} or
    # {#label_report} run as a JSON-LD document ({Result#manifest_jsonld}),
    # schema `kaleidl-label-manifest-jsonld/1`: the fixed JSON-LD
    # envelope with the manifest's records projected as ElementLabels in
    # manifest order. A frozen Hash, Ractor-shareable read-only content;
    # the envelope is emitted with `labels: []` before any run.
    def manifest_jsonld
      ManifestJsonld.project(manifest)
    end

    # The JSON-LD manifest as pretty-printed JSON (2-space indent) with a
    # trailing newline ({Result#manifest_jsonld_json}), frozen; the
    # envelope is always emitted, with `"labels": []` before any run.
    def manifest_jsonld_json
      ManifestJsonld.serialize(manifest)
    end

    private

    # The native result maps are unordered; key them by the tree's
    # document order (pre-order element ids, a repeated id keeping its
    # first position and taking the last value).
    def refresh_result
      @labels_by_element_id = RactorSupport.deep_freeze(
        order_by_document(@session.labels_by_element_id, @tree_snapshot)
      )
      @anchors_by_element_id = RactorSupport.deep_freeze(
        order_by_document(@session.anchors_by_element_id, @tree_snapshot)
      )
    end

    def order_by_document(values, snapshot)
      ordered = {}
      document_ids(snapshot).each do |id|
        next if ordered.key?(id) || !values.key?(id)

        ordered[id] = values[id]
      end
      values.each { |id, value| ordered[id] = value unless ordered.key?(id) }
      ordered
    end

    def document_ids(snapshot, out = [])
      id = snapshot[:id]
      out << id if id.is_a?(String) && !id.empty?
      snapshot[:children].each { |child| document_ids(child, out) }
      out
    end

    # A lightweight id/children mirror of a tree, used only for the
    # document order of the results.
    def snapshot_tree(node)
      if node.is_a?(Hash)
        { id: node["id"], children: Array(node["children"]).map { |child| snapshot_tree(child) } }
      else
        { id: node.id, children: Array(node.children).map { |child| snapshot_tree(child) } }
      end
    end

    def splice_snapshot(node, path, subtree)
      return snapshot_tree(subtree) if path.empty?

      children = node[:children].dup
      children[path.first] = splice_snapshot(children[path.first], path.drop(1), subtree)
      { id: node[:id], children: children }
    end
  end
end
