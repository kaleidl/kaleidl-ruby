# frozen_string_literal: true

module Kaleidl
  # Ractor-isolation support for the library's operating state.
  #
  # Ruby Ractors share only read-only content: a constant carrying a
  # mutable object is an isolation error at the boundary, and a worker
  # may not set a module or class instance variable. Global read-only
  # content (frozen constants, the extension's built-in tables) is
  # shared freely; the per-run state — each Ractor's default
  # {Kaleidl::Context} — lives in that Ractor's own storage, so nothing
  # crosses a Ractor boundary.
  module RactorSupport
    # Key for the per-Ractor bag in Thread.current[] (fiber-local: a
    # Ractor's root fiber has its own copy — nothing is shared with any
    # other Ractor).
    STORE_KEY = :kaleidl_ractor_local

    module_function

    # The calling Ractor's key/value store.
    def store
      Thread.current[STORE_KEY] ||= {}
    end

    # The value stored under +key+ in the calling Ractor, built with the
    # block on first use. The block result belongs to this Ractor.
    def fetch(key)
      current = store
      return current[key] if current.key?(key)

      current[key] = yield
    end
  end
end
