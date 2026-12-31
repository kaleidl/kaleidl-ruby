# frozen_string_literal: true

module Kaleidl
  # The output of an error-tolerant labeling run
  # (kaleidl/kaleidl-rs#136) — {Kaleidl::Engine#label_report}: the labels
  # assigned to each labeled element in document order, keyed by element
  # id (+labels_by_element_id+, alias +labels+) and the document-unique
  # anchors keyed by element id (+anchors_by_element_id+). Both Hashes are
  # frozen, Ractor-shareable read-only content; elements without a
  # non-empty id are omitted, and a repeated id keeps its last entry.
  class Result
    attr_reader :labels_by_element_id, :anchors_by_element_id

    def initialize(labels_by_element_id = {}, anchors_by_element_id = {})
      @labels_by_element_id = RactorSupport.deep_freeze(labels_by_element_id)
      @anchors_by_element_id = RactorSupport.deep_freeze(anchors_by_element_id)
      freeze
    end

    alias labels labels_by_element_id
  end
end
