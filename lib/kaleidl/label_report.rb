# frozen_string_literal: true

module Kaleidl
  # The outcome of an error-tolerant labeling run
  # (kaleidl/kaleidl-rs#136) — {Kaleidl::Engine#label_report}: the
  # {Kaleidl::Result} of the elements that rendered and the per-element
  # {Kaleidl::LabelError}s in document/plan order. +labels_by_element_id+
  # and +anchors_by_element_id+ delegate to +result+.
  class LabelReport
    attr_reader :result, :errors

    def initialize(result:, errors: [])
      @result = result
      @errors = errors.to_a.freeze
      freeze
    end

    def labels_by_element_id
      result.labels_by_element_id
    end

    def anchors_by_element_id
      result.anchors_by_element_id
    end

    # The report's errors as Precono::Diagnostic values, in order.
    def diagnostics
      errors.map(&:diagnostic)
    end
  end
end
