# frozen_string_literal: true

module Kaleidl
  # One element's assigned label: the rendered local (+value+) and
  # global (+reference+) labels, the +hierarchical+ chain path, the raw
  # +sequence_value+, the 1-based +position+, and the +labeller_id+ of
  # the assigning labeller (nilable fields are nil when absent).
  Label = Struct.new(
    :value, :reference, :hierarchical, :sequence_value, :position,
    :labeller_id, keyword_init: true
  ) do
    # The pure-Ruby reference's name for +reference+.
    alias global_value reference
  end
end
