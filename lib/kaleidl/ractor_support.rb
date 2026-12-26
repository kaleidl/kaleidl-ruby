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

    # Deep-freezes +value+ in place and returns it: every String, Hash and
    # Array below it becomes read-only, so the value is Ractor-shareable
    # global content. For data the library owns (fresh from the
    # extension); {deep_freeze_copy} is for caller input.
    def deep_freeze(value)
      case value
      when Hash
        value.each do |key, item|
          deep_freeze(key)
          deep_freeze(item)
        end
      when Array
        value.each { |item| deep_freeze(item) }
      when String
        return value.freeze
      end
      value.freeze
    end

    # A private deep-frozen copy of +value+ — String keys, every String,
    # Array and Hash frozen — so a data object owns its content while the
    # caller's input stays mutable.
    def deep_freeze_copy(value)
      case value
      when Hash
        value.each_with_object({}) do |(key, item), out|
          out[key.to_s] = deep_freeze_copy(item)
        end.freeze
      when Array
        value.map { |item| deep_freeze_copy(item) }.freeze
      when String
        value.dup.freeze
      else
        value
      end
    end
  end
end
