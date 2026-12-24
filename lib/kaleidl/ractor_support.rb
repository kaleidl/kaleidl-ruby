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
    # Key for the per-Ractor bag.
    STORE_KEY = :kaleidl_ractor_local

    module_function

    # The calling Ractor's key/value store: Ractor-local storage
    # (`Ractor.current[]`, CRuby — one bag per Ractor, shared by that
    # Ractor's threads and fibers, invisible to every other Ractor), or
    # the thread-local fallback on engines without it.
    def store
      if ractor_local?
        ::Ractor.current[STORE_KEY] ||= {}
      else
        Thread.current[STORE_KEY] ||= {}
      end
    end

    # The value stored under +key+ in the calling Ractor, built with the
    # block on first use. The block result belongs to this Ractor.
    def fetch(key)
      current = store
      return current[key] if current.key?(key)

      current[key] = yield
    end

    # Whether the engine keeps the store per Ractor (`Ractor.current[]`).
    def ractor_local?
      defined?(::Ractor) && ::Ractor.current.respond_to?(:[]) &&
        ::Ractor.current.respond_to?(:[]=)
    end
  end
end
