# frozen_string_literal: true

module Kaleidl
  # One document-lint finding (kaleidl/kaleidl-rs#136): the rule's stable
  # +code+ (+missing_element_id+, +duplicate_element_id+, +self_target+,
  # +dangling_target+), its +severity+ ("error" or "warning"), the
  # +element+ id it names (nil when it names none) and its +message+. A
  # value: the record and its String members are frozen, Ractor-
  # shareable, and the members read as attributes or as Symbol/String
  # keys (+finding[:code]+, +finding["code"]+).
  DocumentFinding = Struct.new(
    :code, :severity, :element, :message, keyword_init: true
  ) do
    def initialize(*args, **kwargs)
      super
      members.each { |member| self[member].freeze if self[member].is_a?(String) }
      freeze
    end

    # The finding as a Precono::Diagnostic
    # (Kaleidl::Diagnostics.document_lint_diagnostic).
    def diagnostic
      Diagnostics.document_lint_diagnostic(self)
    end
  end
end
