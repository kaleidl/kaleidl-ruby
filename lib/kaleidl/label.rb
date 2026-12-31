# frozen_string_literal: true

module Kaleidl
  # One element's assigned label: the rendered local (+value+) and
  # global (+reference+) labels, the +hierarchical+ chain path, the raw
  # +sequence_value+, the 1-based +position+, the +labeller_id+ of the
  # assigning labeller, and the document-unique +anchor+ the element was
  # assigned (kaleidl/kaleidl-rs#136; nil when the labeller declares no
  # anchor or it renders empty). Nilable fields are nil when absent. A
  # label is a value: its String members and the record itself are
  # frozen, so a labeling result is read-only and Ractor-shareable.
  Label = Struct.new(
    :value, :reference, :hierarchical, :sequence_value, :position,
    :labeller_id, :anchor, keyword_init: true
  ) do
    # The pure-Ruby reference's name for +reference+.
    alias global_value reference

    def initialize(*args, **kwargs)
      super
      members.each { |member| self[member].freeze if self[member].is_a?(String) }
      freeze
    end
  end
end
