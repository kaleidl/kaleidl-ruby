# frozen_string_literal: true

module Kaleidl
  # One element's failure in an error-tolerant {Kaleidl::Engine#label_report}
  # run (kaleidl/kaleidl-rs#136): the element id (+element+, nil when the
  # element has no id or the failure is the run's planning), the
  # KALEIDL_* diagnostic +code+ and the error +message+. A value: frozen,
  # Ractor-shareable.
  LabelError = Struct.new(:element, :code, :message, keyword_init: true) do
    def initialize(*args, **kwargs)
      super
      members.each { |member| self[member].freeze if self[member].is_a?(String) }
      freeze
    end

    # The failure as a Precono::Diagnostic: its code, severity "error",
    # message and the element id carried as the kaleidl.element metadata
    # when the failure names one.
    def diagnostic
      Diagnostics.label_error_diagnostic(self)
    end
  end
end
