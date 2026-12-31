# frozen_string_literal: true

require "json"

module Kaleidl
  # The output of a labeling run — {Kaleidl::Engine#label_report}: the
  # labels assigned to each labeled element in document order, keyed by
  # element id (+labels_by_element_id+, alias +labels+) and the
  # document-unique anchors keyed by element id (+anchors_by_element_id+).
  # Both Hashes are frozen, Ractor-shareable read-only content; elements
  # without a non-empty id are omitted, and a repeated id keeps its last
  # entry.
  class Result
    attr_reader :labels_by_element_id, :anchors_by_element_id

    def initialize(labels_by_element_id = {}, anchors_by_element_id = {})
      @labels_by_element_id = RactorSupport.deep_freeze(labels_by_element_id)
      @anchors_by_element_id = RactorSupport.deep_freeze(anchors_by_element_id)
      freeze
    end

    alias labels labels_by_element_id

    # The label manifest (kaleidl/kaleidl-rs#85): every labeled
    # element's full {Label#manifest} record keyed by element id, in
    # document order — the provenance behind each label, not only its
    # two rendered forms. Elements without a non-empty id are omitted;
    # a repeated id keeps its first position and takes the last label.
    # The manifest is a frozen Hash of frozen records, Ractor-shareable
    # read-only content.
    def manifest
      RactorSupport.deep_freeze(
        @labels_by_element_id.to_h { |id, label| [id, label.manifest] }
      )
    end

    # The label manifest as pretty-printed JSON with a trailing newline
    # (the core's `manifest_json`), frozen; "{}" for an empty manifest
    # on every Ruby version (JSON.pretty_generate({}) differs before
    # Ruby 3.4).
    def manifest_json
      data = manifest
      data.empty? ? "{}\n" : "#{JSON.pretty_generate(data)}\n".freeze
    end
  end
end
