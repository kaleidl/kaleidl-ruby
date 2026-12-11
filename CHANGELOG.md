# Changelog

All notable changes to the `kaleidl` gem are documented here.

## [0.1.12] - 2026-12-11

### Added

- A tree element may carry `"number"`: an explicit sequence value (an
  author's "3bis" or "0") that the engine uses verbatim. An all-digit
  number also moves that element's counter, so the next sibling
  follows on from it; any other value leaves the counter alone
  (kaleidl/kaleidl-rs#19).
- The testsuite's explicit-number vector set (document + expected
  labels), wired into the parity suite.

### Changed

- The vendored vectors are at kaleidl-testsuite v0.1.2
  (engine-verified against kaleidl-rs b1fb5d8).

## [0.1.11] - 2026-12-10

### Fixed

- The prebuilt platform gems load: rb-sys-dock vendors the extension
  per Ruby ABI (lib/kaleidl/<abi>/...), and the loader now tries the
  per-ABI path first with the flat path as fallback (the parsanol-ruby
  `native_load!` shim). The 0.1.10 platform gems are affected — until
  this release, installers on those platforms should pin 0.1.9 (source
  build) or use any 0.1.11+ gem.

## [0.1.10] - 2026-12-10

### Added

- Prebuilt native gems for the supported platforms (the release
  workflow's rb-sys-dock cross-gem matrix): installers no longer need a
  Rust toolchain — each platform gem carries its compiled magnus
  extension, while the plain ruby-platform gem stays a compile-on-
  install source gem. The release workflow now builds one cross gem per
  platform leg and pushes all gems (source + platform) to rubygems.org
  through the existing Trusted Publishing credentials action.

## [0.1.9] - 2026-12-10

### Added

- The magnus-backed native runtime of the kaleidl engine: a rb-sys
  Rust extension (`ext/kaleidl/`) over the kaleidl-rs core (pinned to
  main `2ebd217c14d5245fe2c83b246701463f9415ef94`), exposing
  `Kaleidl::Native` (load_profile / load_yaml / load_lml,
  `Engine.label`, sequence_value, lookup_sequence, version) — ported
  wholesale from the bindings `kaleidl/kaleidl-rs` carried at
  `bindings/ruby`.
- The Ruby-idiomatic layer (`lib/kaleidl.rb`): `Kaleidl.load_profile` /
  `load_yaml` / `load_lml` / `sequence_value` / `lookup_sequence` /
  `version`, `Kaleidl::Engine` and the `Kaleidl::Label` struct.
- The RSpec parity suite over the vendored kaleidl-testsuite v0.1.1
  vectors (byte-exact golden-tree parity over every vector run, plus
  loader, Engine-field and sequence surface tests).
- CI (`ci.yml`: testsuite `diff -r` gate, compile, rspec) and the
  tokenless Trusted Publishing release workflow (`release.yml`).

The bare-name `kaleidl` gem record continues from the pure-Ruby
reference's 0.1.x line (which ended at 0.1.8); 0.1.9 is the first
unused version on the record, per the fleet scheme (all runtimes at
the fleet version 0.1.9).
