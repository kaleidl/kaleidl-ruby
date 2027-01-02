# AGENTS.md

Repository guide for coding agents working in **kaleidl-ruby**, the Ruby
runtime of Kaleidl and its implementation of MN 112 (the published document
labeling specification, LADL). Read this file and `CONTRIBUTING.md` first.

## What this repository is

- A port, not a binding: a
  [magnus](https://github.com/matsadler/magnus) native extension
  (`ext/kaleidl`, crate `kaleidl_ruby`) over the Rust core, published as
  `kaleidl` on RubyGems and continuing the gem record of the
  [original pure-Ruby implementation](https://github.com/kaleidl/kaleidl).
- **The conformance reference is `kaleidl-rs`** (the Rust core), consumed
  as a pinned git rev in `ext/kaleidl/Cargo.toml`. A change to labeling
  behavior lands there first, with the vectors that pin it, and flows out
  through `kaleidl-testsuite`. A labeling difference against the core is a
  conformance failure, not a behavior to add here.
- Ruby 3.1 or newer (gemspec floor); CI runs 3.1–4.1. Prebuilt platform gems
  cover macOS, Linux, Windows (arm64 and x86_64); the source gem compiles
  on install.
- The fleet uses patch versions; this native gem continues its own version
  sequence on the same release.

## Layout

| Path | What lives there |
| --- | --- |
| `ext/kaleidl/` | The magnus extension: `src/lib.rs`, `extconf.rb` (rb-sys), `Cargo.toml` (pinned core rev, `magnus 0.9.5`, `rb-sys 0.9.130`) |
| `lib/kaleidl.rb`, `lib/kaleidl/` | Ruby surface: `engine`, `content_element`, `label`, `label_report`, `result`, `profile`, `cli`, `conventions`, `flavors`, `manifest_jsonld`, `ractor_support`, `asciidoctor_numbering`, `version` |
| `lib/kaleidl/conventions.json`, `flavors.json` | Vendored catalogues from kaleidl-testsuite — never hand-edit |
| `exe/kaleidl` | The `kaleidl` command-line tool |
| `spec/` | RSpec suites: golden parity, engine, loaders, CLI, Ractors, JSON-LD, lint, conventions/flavors |
| `vectors/` | Vendored snapshot from kaleidl-testsuite at `TESTSUITE_REF` — never hand-edit |
| `examples/`, `tools/` | `quickstart.rb`, `asciidoctor_numbering.rb`, `metanorma_style/`; `tools/coverage.rb` (stdlib Coverage) |

## Build and test

Ruby 3.1+ and a Rust toolchain. The extension compiles through the rb-sys
task; Fluent CLDR selectors need `RHOELLA_CLDR_DATA` (CI checks out
`rhoella/rhoella-cldr` and points at its `data/`).

```sh
bundle install
bundle exec rake compile   # builds the magnus extension into lib/kaleidl/
bundle exec rspec          # the parity + surface suite
bundle exec ruby tools/coverage.rb   # statement coverage (CI: Linux, Ruby 4.1)
```

Gem packaging (the gem-install smoke CI builds the source gem):

```sh
bundle exec rake build                # source gem (compile on install) -> pkg/
bundle exec rake gem:native:any       # same, via rake gem:platform:any gem
```

- CI and the release cross-gems pin Rust **1.100.0** (`RUST_TOOLCHAIN` in
  `release.yml`). Do not float it: Rust 1.101 switched windows-gnu to the
  native static-TLS `thread_local!`, which aborts a host whose threads
  predate the extension (`kaleidl/kaleidl#107`).
- Ruby 3.2's headers need `BINDGEN_EXTRA_CLANG_ARGS="-include stdbool.h"`
  for the compile; the Windows leg pins `RUST_TARGET=x86_64-pc-windows-gnu`.

## Conventions

### Vendored and generated files — never hand-edit

- `vectors/` is a vendored snapshot of kaleidl-testsuite at `TESTSUITE_REF`
  (`.github/workflows/ci.yml`); CI diffs it against that tag. Re-vendor and
  bump the pin deliberately.
- `lib/kaleidl/conventions.json` and `lib/kaleidl/flavors.json` are embedded
  verbatim from kaleidl-testsuite `data/` (`kaleidl-conventions/1`,
  `kaleidl-flavors/1`); re-copy from the testsuite, never edit.
- `lib/kaleidl/*.{so,bundle,dylib,dll}`, `target/`, `pkg/`, `vendor/` are
  build output (gitignored).

### Conformance and Ractor behavior

- Labeling follows the core through `kaleidl-testsuite`; the parity specs
  assert exact labels over every vector set. Do not "fix" a label here.
- The extension is marked Ractor-safe; results are deep-frozen and shareable
  (`ractor_support.rb`, `spec/ractor_spec.rb`, `spec/ractor_conformance_spec.rb`).

### Version sync and releases

- Patch versions on this line: the maintainer sets the number and bumps
  `lib/kaleidl/version.rb`, `ext/kaleidl/Cargo.toml`, `Cargo.lock`,
  `CITATION.cff` and the changelog in a PR. Never pick a version unasked.
- Publishing goes through the `release` workflow (`workflow_dispatch`,
  `dry_run` input): it cross-builds the platform gems through rb-sys-dock,
  packages the source gem, and pushes via RubyGems Trusted Publishing. It
  refuses a version already claimed. After the push it creates the
  annotated `v<version>` tag on the release commit and a GitHub Release
  from the version's `CHANGELOG.md` section, with `GITHUB_TOKEN` (so no
  other workflow is chain-triggered). `release-notes.yml`
  (`workflow_dispatch`, `tag` input) backfills or refreshes the GitHub
  Release for an existing tag. Never publish by hand.

### Commits and pull requests

- Commit style: imperative subject with a type prefix (`feat:`, `fix:`,
  `docs:`, `chore:`, `release:`) and the issue reference, e.g.
  `fix: ... (kaleidl/kaleidl-ruby#NNN)`. Match `git log --oneline`.
- **No AI attribution.** Commits carry the human author only: no
  `Co-authored-by:` trailers, no "Generated with ..." footers, no invented bot identities.
- **Stage explicitly.** Always `git add <explicit paths>`; never `git add -A`,
  `git add .` or `git add -u`. Check `git diff --cached --name-only` before
  committing; no `.claude/` path, worktree or local note may be staged.
- **Pull requests only.** Never commit to `main`, never push to `main`, never
  push tags, never merge a PR. Branch from `main`, push, open a PR; CI green.
- Never delete source files you did not create; flag them instead. Every
  public method and behavioral edge case gets a spec; assert behavior.
- Development dependencies go in the `Gemfile`, never the gemspec — consumers
  of the published gem must not resolve them. Runtime deps: `precono`, `rb_sys`.
- **Where to change what** — extension: `ext/kaleidl/src/lib.rs`; Ruby
  surface: `lib/kaleidl/*`; CLI: `lib/kaleidl/cli.rb` + `exe/kaleidl`;
  catalogues: `lib/kaleidl/conventions.rb`/`flavors.rb` and the vendored JSON.

## References

- [CONTRIBUTING.md](CONTRIBUTING.md) · [SECURITY.md](SECURITY.md) · [kaleidl.org](https://www.kaleidl.org)
- MN 112 (LADL), the published specification: https://metanorma.github.io/docs/documents/112/document.html
- [kaleidl-testsuite](https://github.com/kaleidl/kaleidl-testsuite) — `RUNTIME-CONTRACT.md` is normative for the vector contract.
