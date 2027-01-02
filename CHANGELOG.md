# Changelog

All notable changes to the `kaleidl` gem are documented here.

## [0.1.47] - 2027-01-02

### Changed

- The conformance core pin moves to kaleidl-rs `fd7cdce` (0.1.36): the
  dependency floors refresh to `rhoella` 0.3.83 and `parsanol` 1.8.45,
  and the core release adds signed release manifests with keyless
  Sigstore signatures. `Cargo.lock` carries `kaleidl` 0.1.36 on the
  `yaml_serde`/`libyaml-rs` YAML backend, with no
  `unsafe-libyaml`/`serde_yaml_ng`.
- The testsuite pin `TESTSUITE_REF` moves to kaleidl-testsuite v0.1.18
  (vector content unchanged; the snapshot adds the Atheris fuzz target
  for the Python LML parsers and signed snapshot releases).

## [0.1.46] - 2027-01-02

### Added

- Linear-time Asciidoctor xref postprocessing (kaleidl/kaleidl-ruby#181):
  `KaleidlAsciidoctor::XrefLabels` scans the rendered HTML in one forward
  pass instead of rescanning to the end for `</a>` from every unclosed
  anchor through `gsub`, closing the CodeQL `rb/polynomial-redos` alert
  while keeping the labelled, unlabelled (nested markup preserved) and
  malformed-anchor behaviour. The scan uses fixed-string Regexp patterns
  so it runs on Ruby 3.1–4.1; a regression spec covers 50,000 unclosed
  anchors.
- Release tags and GitHub Releases (kaleidl/kaleidl-ruby#182): after the
  gems are pushed, the `release` workflow creates the annotated
  `v<version>` tag on the release commit and a GitHub Release with the
  version's `CHANGELOG.md` section as notes (with `GITHUB_TOKEN`;
  `contents: write` on the release job only). `release-notes.yml`
  (`workflow_dispatch`, `tag` input) backfills or refreshes the Release
  for an existing tag.

### Changed

- The conformance core pin moves to kaleidl-rs `13a0c1d` (0.1.35): the
  YAML loader moves from `serde_yaml_ng`/`unsafe-libyaml`
  (RUSTSEC-2024-0449) to `yaml_serde` 0.10 over `libyaml-rs`, and the
  core release adds release assets and engineering gates. `Cargo.lock`
  drops `unsafe-libyaml` and `serde_yaml_ng` and adds `yaml_serde` and
  `libyaml-rs`.
- The testsuite pin `TESTSUITE_REF` moves to kaleidl-testsuite v0.1.17
  (vector content unchanged; the snapshot adds the compiled-profile
  schema `kaleidl-profile-compiled/1`, its fixture snapshots and docs,
  and a refreshed API-parity matrix).

## [0.1.45] - 2027-01-01

### Added

- RubyGems Sigstore attestations (kaleidl/kaleidl-ruby#178): the release
  job's `ruby/setup-ruby` now sets `rubygems: latest`, so `gem push` runs
  on RubyGems 4.1+ and signs every pushed gem automatically through the
  GitHub Actions OIDC token (the attestations API lists them at
  `https://rubygems.org/api/v1/attestations/kaleidl-<version>.json`).
- GitHub artifact attestations (kaleidl/kaleidl-ruby#178): the release
  job generates a CycloneDX SBOM (anchore/sbom-action) and records
  build-provenance and SBOM attestations for `pkg/*.gem` with
  `actions/attest`; `README.md` documents the `gh attestation verify`
  commands.

### Changed

- The magnus extension dependency floor moves to 0.10.0 (was 0.9.5;
  magnus 0.10 removes the deprecated `old-api` feature and adds the
  Ruby 4.1 embedding and `nogvl` APIs); `Cargo.lock` refreshed.
- The conformance core pin moves to kaleidl-rs `b93663f9` (0.1.34);
  `TESTSUITE_REF` stays `v0.1.16`.

## [0.1.44] - 2027-01-01

### Changed

- The core pin moves to kaleidl-rs 0.1.33 (`9ba2802`, the wave-8
  core); no Ruby API or engine changes. The testsuite pin `TESTSUITE_REF`
  moves to kaleidl-testsuite v0.1.16 (vector content unchanged; the
  snapshot adds the SMART Information Model 2.1 crosswalk
  documentation).

## [0.1.43] - 2027-01-01

### Added

- Repository guide `AGENTS.md` (kaleidl/kaleidl-ruby#172).

### Changed

- The core pin moves to kaleidl-rs 0.1.32 (`f946b959`, the wave-7 core
  carrying `AGENTS.md`); the testsuite pin `TESTSUITE_REF` moves to
  kaleidl-testsuite v0.1.15 (vector content unchanged from v0.1.14; the
  snapshot adds the JSON-LD conformance-kit mode and the canonical
  schema `$id` catalogue).

## [0.1.42] - 2026-12-31

### Added

- JSON-LD label manifest export (kaleidl/kaleidl-ruby#169, parity with
  the other runtimes; schema `kaleidl-label-manifest-jsonld/1`):
  `Kaleidl::Result#manifest_jsonld` / `#manifest_jsonld_json` and
  `Kaleidl::Engine#manifest_jsonld` / `#manifest_jsonld_json` project
  the label manifest as the fixed JSON-LD envelope (`@context`, `@type`
  `LabelManifest`, `schema`, `labels`): one `ElementLabel` per manifest
  record in manifest order with the fixed key order (`@type`,
  `element`, `assignment`, `reference`, `hierarchical`,
  `sequence_value`, `position`, `labeller_id`, `anchor`; `anchor` null
  when absent). All frozen and Ractor-shareable;
  `Kaleidl::ManifestJsonld` implements the projection.
  `manifest_jsonld_json` pretty-prints the envelope with 2-space indent
  and a trailing newline, and an empty manifest emits the envelope with
  `"labels": []` verbatim on every Ruby version (Ruby < 3.4 renders an
  empty array differently in `JSON.pretty_generate`). `kaleidl label
  --format jsonld` prints the JSON-LD manifest, and the gemspec
  summary/description describe the engine across the four runtimes.

### Changed

- Core pinned to kaleidl-rs 0.1.31 (`591206d`, the JSON-LD label
  manifest export in the core, CLI and wasm).
- Vectors synced to kaleidl-testsuite v0.1.14 (the ISO/IEC
  clause-prefixed numbering profile, the JSON-LD manifest expected
  files for the golden and anchors trees, and the render-error
  label-report vector); CI pins `TESTSUITE_REF` v0.1.14.

## [0.1.41] - 2026-12-31

### Added

- CLI: the Metanorma flavor profile library (kaleidl/kaleidl-ruby#159,
  kaleidl/kaleidl-testsuite#133) — `kaleidl profile list --flavors
  [--json]` prints the 36 embedded flavor profiles (`bipm`, `bsh`, …,
  `wmo`) as `<id><TAB><title><TAB><description>` lines in catalogue
  order (the multi-line descriptions' whitespace collapsed to single
  spaces) or a JSON array of `{id, title, description}` entries;
  `profile list` without the flag (or with `--conventions`) stays the
  seven conventions, and `--conventions`/`--flavors` are mutually
  exclusive. `kaleidl init --flavor ID [--format lml|yaml] [--out
  FILE]` writes a flavor's source (default LML) to stdout or to FILE,
  and an unknown id exits 2 naming the valid ids. `Kaleidl::Flavors`
  loads the catalogue embedded verbatim from the testsuite's
  `data/flavors.json` (schema `kaleidl-flavors/1`).
- The label manifest library API (kaleidl/kaleidl-ruby#163, parity with
  the pure-Ruby reference and the other runtimes):
  `Kaleidl::Label#manifest` returns the string-keyed provenance record
  (`assignment`, `reference`, `hierarchical`, `sequence_value`,
  `position`, `labeller_id`, `anchor`), `Kaleidl::Result#manifest` /
  `#manifest_json` and `Kaleidl::Engine#manifest` / `#manifest_json`
  key every record by element id in document order as pretty JSON with
  a trailing newline (empty `{}` / `"{}\n"` before any run, after a
  planning failure, and after `relabel` matching a fresh label of the
  edited tree), all frozen and Ractor-shareable. The native extension's
  `labels_by_element_id` / `anchors_by_element_id` maps are now keyed in
  document order (a repeated id keeps its first position and takes the
  last label / anchor), and `kaleidl label --format manifest` and
  `verify` provenance use the `Label#manifest` / `Engine#manifest` API
  instead of a local record walk, with byte-identical output.
- CLI: `kaleidl label-report [--catalog FILE] [--compiled] [--format
  json|text] PROFILE DOCUMENT` (kaleidl/kaleidl-ruby#164) — the
  error-tolerant labeling run from the command line. `--format json`
  (default) prints the conformance report shape as pretty JSON with a
  trailing newline: `{labels, anchors, errors}` with labels and anchors
  keyed by element id in document order and errors in document/plan
  order (`{element, code, message}`, `element` null when unnamed);
  `--format text` prints one `label<TAB>id<TAB>assignment<TAB>reference
  <TAB>anchor` line per labeled element then one `error<TAB>element
  <TAB>code<TAB>message` line per error. Exits 0 even when `errors` is
  non-empty, 1 on profile/document load failures and 2 on usage errors.

### Changed

- Vectors synced to kaleidl-testsuite v0.1.12 (the Metanorma flavor
  profile corpus: 36 real flavor profiles with probe trees and expected
  maps); CI pins `TESTSUITE_REF` v0.1.12.

## [0.1.40] - 2026-12-31

### Added

- Anchors, document lint and error-tolerant labeling
  (kaleidl/kaleidl-ruby#150, parity with kaleidl/kaleidl-rs#136; the
  core pin moves to kaleidl-rs main 375fa10):
  - Anchors: a `Labeller`'s optional `anchor` inline template pattern
    assigns each labeled element a document-unique anchor (collisions
    suffixed `-2`, `-3`, …; an empty render assigns none). `Label`
    carries `anchor`, `Engine#anchors_by_element_id` exposes them keyed
    like `labels_by_element_id`, `relabel` recomputes them so the
    incremental result equals a fresh label, and the manifest output
    (`label --format manifest`) includes `anchor`; `verify` provenance
    carries `anchor` when the profile assigns one.
  - Document lint: `Kaleidl.lint_document(tree)` returns the findings of
    the content tree without a profile as frozen `Kaleidl::DocumentFinding`
    values (`code`, `severity`, `element`, `message`) —
    `missing_element_id` (warning), `duplicate_element_id`, `self_target`
    and `dangling_target` (errors) in depth-first pre-order, per element
    in that fixed order — and
    `Kaleidl.document_lint_diagnostics(findings)` maps them to public
    Precono diagnostics with the `kaleidl.element` extension attribute.
  - Error-tolerant labeling: `Engine#label_report(tree)` returns a
    `Kaleidl::LabelReport` — the partial `Result` (`labels_by_element_id`
    / `anchors_by_element_id`) and the `LabelError`s (`element`, `code`,
    `message`) in document order; a planning failure yields an empty
    result and one element-less error, and a clean run equals `label`.
    `Kaleidl.label_error_diagnostics` / `LabelError#diagnostic` map a
    failure to its Precono diagnostic.
  - Precono: the `kaleidl` profile fragment declares the four
    document-lint codes, the core error codes, and the `kaleidl.element`
    extension (`public`, `Diagnostic`).
  - CLI: `kaleidl diff OLD_PROFILE NEW_PROFILE DOCUMENT [--format
    text|json]` compares assignment, reference, hierarchical and anchor
    per element id; `kaleidl lint-document DOCUMENT [--format
    text|json|sarif]` lints a content tree.
- Downstream integration example: a Metanorma-style standard numbered by
  the Asciidoctor adapter (kaleidl/kaleidl-ruby#151) —
  `examples/metanorma_style/` carries `document.adoc` (Metanorma-flavoured
  header, Foreword, Introduction, numbered clauses and subclauses, terms
  and definitions, figures and tables with `[#fig-…]`/`[#tab-…]` ids,
  notes, example, list, annex, bibliography and footnote), `profile.yaml`
  (the ISO/IEC profile copied from the vendored testsuite vectors with
  provenance) and `metanorma_style.rb`, which prints every label's
  assignment and reference forms, the numbered section titles and the
  `<<id>>` cross-references rendered with the reference labels; the
  README adds an Integrations → Metanorma bullet pointing at it;
  `spec/metanorma_style_spec.rb` pins the example's labels, captions and
  xrefs so it cannot rot.
- CLI: the convention profile library (kaleidl/kaleidl-ruby#149,
  kaleidl/kaleidl-testsuite#121) — `kaleidl profile list [--json]`
  prints the seven embedded conventions (`ietf-rfc`, `ieee-sa`, `legal`,
  `patents`, `academic`, `book`, `markdown-docs`) as
  `<id><TAB><title><TAB><description>` lines in catalogue order, or a
  JSON array of `{id, title, description}` entries with `--json`;
  `kaleidl init CONVENTION [--format lml|yaml] [--out FILE]` writes the
  convention's LML source (default) or its YAML realization to stdout,
  or to FILE with `--out`, and an unknown convention exits 2 naming the
  valid ids. `Kaleidl::Conventions` loads the catalogue embedded
  verbatim from the testsuite's `data/conventions.json` (schema
  `kaleidl-conventions/1`).

### Changed

- The Asciidoctor adapter maps Metanorma-style front and back matter:
  `[preface]` sections are unnumbered (an Introduction's subclauses
  number 0.1, 0.2 through `IntroductionContext`), `[bibliography]` list
  entries are numbered bibliography items (`[1]`, `[2]`), and subclauses
  carry `SubclauseContext` so notes and examples inside a subclause bind
  the profile's subclause labellers instead of continuing the enclosing
  clause's counter.

## [0.1.39] - 2026-12-30

### Added

- Precono 0.1.2 (schema 0.3.0) classification, fixes and SARIF
  (kaleidl/kaleidl-ruby#143): the `kaleidl` profile fragment targets
  schema 0.3.0 and declares `classification` on the `kaleidl.profile`
  channel (`internal`) and the `kaleidl.instance` (`public`) /
  `kaleidl.path` (`internal`) extensions; `Kaleidl::Diagnostics`
  diagnostics carry the `internal` classification and an
  `unreachable_instance` lint finding carries a machine-applicable
  `fix` — a safe deletion whose abstract `Precono::Location` names the
  instance by `symbol`; channel events carry the channel's declared
  classification; `kaleidl lint --sarif` prints the lint findings as
  `Precono.to_sarif` SARIF 2.1.0 JSON.

## [0.1.38] - 2026-12-29

### Changed

- magnus 0.9.5: the extension builds against the upstream release, which
  carries the Windows Ruby 4.1 64-bit `rb_len_t` fix; the vendored
  magnus 0.9.4 patch and its `[patch.crates-io]` entry are removed
  (kaleidl/kaleidl-ruby#95).
- Vectors synced to kaleidl-testsuite v0.1.10 (the LML modules,
  collection cross-references and label manifest tranche); CI pins
  `TESTSUITE_REF` v0.1.10.

## [0.1.37] - 2026-12-29

### Added

- Precono adoption (Precono P4, kaleidl/kaleidl#114): the `precono`
  (~> 0.1) runtime dependency; the `kaleidl` profile fragment
  (`lib/kaleidl/diagnostics/profile.json`) declaring the lint and CLI
  codes, the `kaleidl.instance` / `kaleidl.path` extensions and the
  `kaleidl.profile` channel; `Kaleidl::Diagnostics` — a per-Ractor
  diagnostic sink (default `StderrHandler`, host-configurable), a
  per-Ractor `ChannelLogger` (default `NullHandler`) and the
  `Kaleidl.precono_profile` / `Kaleidl.precono_channels` provider API.
  CLI and Asciidoctor warnings emit `Precono::Diagnostic` values;
  `Kaleidl.lint_diagnostics(profile)` returns one diagnostic per lint
  finding; profile loading emits telemetry on the `kaleidl.profile`
  channel; `warm!` resolves the Precono classes for worker Ractors.

## [0.1.36] - 2026-12-28

### Added

- `Kaleidl::Engine#relabel(path, subtree)` (kaleidl/kaleidl-rs#91): the
  incremental relabel. `label` now keeps the labeled tree in a native
  session (`Kaleidl::Native::Session`, new), and `relabel` re-labels one
  replaced subtree — `path` is its child-index path from the root — from
  the checkpoint the last run left: the subtree is planned from the
  counters as they stood at its entry, the counters are replayed over
  the entries after it, and only the labels that moved are rendered
  again; `labels_by_element_id` then equals a full `label` of the edited
  tree (spec: every subtree of five vector documents, three edits each,
  chained). The pinned core moves to 5e7bf9a (the `Session`).
- `kaleidl lint [--format text|json] PROFILE...` and `Kaleidl.lint(profile)`
  / `Profile#lint` (kaleidl/kaleidl-rs#101): the profile lint — instances
  no path from the style reaches, contexts no labeller labels in,
  labellers without a template (an error), duplicate labeller ids and
  sequences shadowing a built-in, most severe first; the CLI prints one
  finding per line (path, severity, code, instance, message) or a
  `{path: [findings]}` JSON object and exits 1 on an error finding. The
  pinned core moves to 3c1cc1d (the lint itself).

### Changed

- The pinned core moves to 8ce5079 (kaleidl/kaleidl-testsuite#90): the
  relabel core (`Engine::relabel` / `Engine::checkpoint`,
  kaleidl/kaleidl-rs#91 — the `Engine#relabel` binding is its own PR),
  the non-exhaustive `Error` (kaleidl/kaleidl-rs#98; a failure kind added
  upstream now maps to the gem's base `Kaleidl::Error` instead of failing
  to compile) and the hardened `positional()` (kaleidl/kaleidl-rs#99).
  Same labels: the vector parity and golden suites pass unchanged.
- The release workflow refuses a version RubyGems already has
  (kaleidl/kaleidl-testsuite#94): the preflight job runs the testsuite's
  `check_version_available.sh` against the gem's version before any
  cross-build starts.

## [0.1.35] - 2026-12-27

### Fixed

- The Windows binaries build with Rust 1.100.0 again
  (kaleidl/kaleidl#107): Rust 1.101 switched the windows-gnu targets to
  the native static-TLS `thread_local!` implementation, whose TLS block
  Windows initialises only for the thread that loads the extension and
  for threads created afterwards — a host that requires `kaleidl` after
  its worker threads exist (metanorma's parallel output stage) aborted
  on the first thread-local read inside the engine. 0.1.33 and 0.1.34
  were built with it; 0.1.32 is the last release without the defect.
  The release workflow pins the cross-build toolchain (`RUST_TOOLCHAIN`),
  CI compiles with the same one, and a Windows CI leg now loads the
  extension after a thread exists and labels from that thread — it must
  answer, not abort. The pin stays until the engine's thread-local caches
  degrade gracefully instead of panicking.

### Added

- The Asciidoctor adapter ships in the gem
  (kaleidl/kaleidl-ruby#108): `lib/kaleidl/asciidoctor_numbering.rb` —
  `KaleidlAsciidoctor.registry(profile)` (the numbering Treeprocessor
  plus the xref postprocessor) and `KaleidlAsciidoctor.register!` for the
  `:kaleidl-profile:` document-attribute form
  (`asciidoctor -r kaleidl/asciidoctor_numbering -a kaleidl-profile=…`);
  `examples/asciidoctor_numbering.rb` stays as the standalone command
  line. `asciidoctor` remains a development dependency: the file is
  required only where Asciidoctor is installed. README documents both
  ways in and the list of what Asciidoctor's own numbering cannot
  express. Specs cover the attribute form.
- Compiled profiles (kaleidl/kaleidl-rs#86): `Profile#to_compiled` /
  `Kaleidl.profile_to_compiled(profile)` write the core's cache form (a
  `kaleidl-profile-compiled/1` JSON envelope) and
  `Kaleidl.load_profile_compiled(source)` restores the identical
  `Kaleidl::Profile` without the grammar — about 100× faster than the
  LML load in the core's `bench` table — refusing a foreign schema tag
  and anything the loaders refuse. The CLI gains `kaleidl compile
  PROFILE [OUT]` and `kaleidl label --compiled PROFILE DOCUMENT`. The
  pinned core moves to e9a10c8 (kaleidl/kaleidl-rs#88, #90).
- The `kaleidl` command line (kaleidl/kaleidl-ruby#107): the gem ships
  `exe/kaleidl` — `kaleidl label PROFILE DOCUMENT [--catalog FILE]
  [--format json|text]` prints the labels keyed by element id
  (`assignment` and `reference`) for a document tree in the testsuite
  vectors' JSON shape; `kaleidl to-lml PROFILE` prints the canonical
  LML realization; `kaleidl validate PROFILE...` loads each profile
  (exit 1 on the first failure); `kaleidl version` prints the gem and
  engine versions. A profile parses as YAML when its path ends in
  `.yaml`/`.yml`, otherwise as LML.
- `kaleidl label --format manifest` (kaleidl/kaleidl-rs#85): the
  explainable-labels form — one entry per labeled element id in
  document order carrying the full {Kaleidl::Label} record:
  `assignment`, `reference`, `hierarchical` (the ancestor-chain path),
  `sequence_value`, `position` and `labeller_id`. The same entries, in
  the same order, as the core's `manifest` bin for the same inputs.
- Asciidoctor numbering prototype (kaleidl/kaleidl-ruby#108):
  `examples/asciidoctor_numbering.rb` — an Asciidoctor Treeprocessor
  (`KaleidlAsciidoctor::Numbering`) that maps a document to the MN 112
  element vocabulary (sections → clauses/subclauses, an appendix →
  annex + annex clauses, an image block → figure, table, example, NOTE,
  ordered/unordered list items), labels it with a profile and writes
  `kaleidl-assignment` / `kaleidl-reference` attributes onto the nodes,
  the assignment onto the section titles, and the profile's assignment
  into the block captions (replacing Asciidoctor's own counters); a
  companion postprocessor (`KaleidlAsciidoctor::XrefLabels`, registered
  together via `KaleidlAsciidoctor.registry`) renders `<<id>>` xrefs
  with the target's reference label. Dev-only: `asciidoctor` (and
  `logger`, which it needs on Ruby 4.0+) join the Gemfile.

### Changed

- Release workflow: the dock images are built on the stable
  rake-compiler-dock 1.13.0 base, which carries the Ruby 4.1.0 final
  cross rubies, so the derived stage that rebuilt them on the rc2 base
  (`.github/dock/Dockerfile.ruby-4.1.0` and the vendored musl patch) is
  dropped (kaleidl/kaleidl-ruby#104).
- Prebuilt binaries are much smaller (kaleidl/kaleidl-ruby#106): the
  release profile embeds line tables only (`debug = "line-tables-only"`)
  and builds with thin LTO instead of full DWARF with LTO off. Linux
  and Windows gems carried 15+ MB of DWARF per binary (78–88 MB per
  gem); Rust panic backtraces still print file:line.

## [0.1.34] - 2026-12-26

### Changed

- Ruby 4.1 binaries are now built against Ruby 4.1.0 final on every
  platform (0.1.29–0.1.33 built them against 4.1.0-preview2, whose ABI
  version 8 the final keeps loadable). The release workflow builds the
  4.1.0 cross ruby into its dock images with rake-compiler-dock's own
  recipe for 4.1.0 final (rake-compiler-dock#224: the patched tarball
  as the cross source, `rake-compiler cross-ruby` with the platform
  flags, the per-platform post-processing;
  `.github/dock/Dockerfile.ruby-4.1.0`), because the stable
  rake-compiler-dock image carrying it is not released yet
  (rake-compiler-dock#222). The stage drops with that image.

## [0.1.33] - 2026-12-26

### Fixed

- Windows Ruby 4.1: the mingw-ucrt Ruby 4.1 extension is now built
  against the 4.1.0-preview2 cross ruby — the 64-bit `rb_len_t` Windows
  ABI that Ruby 4.1.0 final keeps — like every other platform, replacing
  the 4.1.0-preview1 build that 0.1.29–0.1.32 shipped (Windows has no
  ABI version check at load). magnus 0.9.4 casts lengths `as c_long`,
  32-bit on Windows, so the gem builds against a vendored magnus 0.9.4
  carrying the length-type patch (`ext/kaleidl/vendor/magnus`, a
  `[patch.crates-io]` entry in the workspace manifest) until an upstream
  magnus release does (kaleidl/kaleidl-ruby#95). The release workflow's
  mingw-ucrt legs use the same dock image as the other platforms.
- Release workflow: the rb-sys dock downloads retry for up to three
  minutes (`--retry 10 --retry-delay 10 --retry-max-time 180`); a
  0.1.32 cross-build leg met a raw.githubusercontent.com 503 outage
  longer than the previous 25-second window.

## [0.1.32] - 2026-12-25

### Changed

- README: Ruby 4.1.0 final status — the 4.1 platform gems (ABI version
  8, built against 4.1.0-preview2, which the final keeps) load on the
  final release and the suite passes on a 4.1.0 runtime; the Windows
  Ruby 4.1 binary stays the 4.1.0-preview1 build because magnus 0.9.4
  cannot compile against the final's 64-bit `rb_len_t`
  (kaleidl/kaleidl-ruby#95). Release workflow comments updated to match.

### Fixed

- Release workflow: the rb-sys dock Dockerfile and setup-script
  downloads retry on transient `raw.githubusercontent.com` failures
  (`--retry 5 --retry-all-errors`); two 0.1.31 cross-build legs were
  lost to raw 503s before a rerun succeeded.

## [0.1.31] - 2026-12-25

### Changed

- Every value the API returns is a frozen, Ractor-shareable value: a
  loaded `Profile` and its `Instance` records (`properties` a
  deep-frozen copy with String keys), the labels of a run (`Label`
  records and the `labels_by_element_id` Hash), the `lookup_sequence`
  specs (builtin and registered alike), and the `sequence_value` /
  `to_lml` / `version` strings. A profile loaded once is handed to
  worker Ractors as-is — no `Ractor.make_shareable` step, no copy
  (kaleidl/kaleidl-ruby#87, kaleidl/kaleidl-ruby#88,
  kaleidl/kaleidl-ruby#89).
- Ractor conformance spec covers the full worker surface — `to_lml`,
  the profile lookups, the typed errors, a shareable `ContentElement`
  tree, an engine built through a shareable Context, nested and
  parallel Ractors — and asserts the shareability of every result
  (kaleidl/kaleidl-ruby#90).

### Fixed

- The default Context is per Ractor, not per thread or fiber: the
  per-Ractor store moved from `Thread.current[]` (fiber-local — every
  `Fiber` and `Thread` of a Ractor got its own `Kaleidl.context`, so a
  sequence registered in one was invisible in another) to
  `Ractor.current[]`, which one Ractor's threads and fibers share
  (kaleidl/kaleidl-ruby#86).

## [0.1.30] - 2026-12-24

### Added

- `Kaleidl::Context` — the operating state of a run: the sequence
  registry (the core's built-in MN 112 declarations plus the specs
  registered into the Context) and the engine builder that reads it.
  `Kaleidl.context` keeps the calling Ractor's default Context; the
  module-level API delegates to it and every operation accepts an
  explicit `context:` (`load_profile` / `load_yaml` / `load_lml` /
  `sequence_value` / `lookup_sequence` / `version`, and
  `Engine.new(..., context:)`). A Context is complete on its own and
  can be created and used inside any Ractor: `register_sequence`,
  `lookup_sequence`, `registered_sequence_names`, `sequence_value`,
  `load_profile` / `load_yaml` / `load_lml`, `profile_to_lml`,
  `engine`, `version`, `clear`. Registered specs are frozen copies the
  Context owns; contexts are independent, and a Context crosses a
  Ractor boundary only when made shareable (read-only).
- `Kaleidl.warm!` resolves the autoload tree in the main Ractor at
  load (`require "kaleidl"` runs it), so a fresh Ractor runs the public
  API with no setup or publish step.
- Ractor conformance spec (`spec/ractor_conformance_spec.rb`) and the
  Context spec (`spec/context_spec.rb`): the public API inside a fresh
  `Ractor.new`, main-Ractor context state asserted not to leak into
  workers (and back), a shareable Context across the boundary, and the
  constants asserted shareable read-only content.

## [0.1.29] - 2026-12-24

### Fixed

- Release workflow: the Ruby 4.1 prebuilt extension was built against
  4.1.0-preview1 (the rb-sys dock image's cross ruby), which Ruby
  4.1.0-preview2 rejects with `incompatible ABI version of binary`. The
  cross-build now rebuilds the rb-sys dock image on the rake-compiler-dock
  1.13.0.rc2 base — which carries the 4.1.0-preview2 cross rubies — so the
  `lib/kaleidl/4.1/` binary loads on the current Ruby 4.1. The Windows
  UCRT gems keep the 4.1 build from the preview1 image (4.1.0-preview2
  made `rb_len_t` 64-bit there, which magnus 0.9.4 cannot compile
  against; Windows has no ABI version check at load).
- Release workflow: the darwin dock images now install the `file`
  package so the rb-sys `osxcross-shebang.sh` can add the missing
  `#!/bin/sh` line to the osxcross wrapper scripts. Without it the
  4.1 darwin extension failed to compile rb-sys's stable-API shim and
  imported `impl_rstring_len` / `impl_rstring_ptr` / `impl_rarray_len`
  undefined (a "missing symbol called" crash at the first call).
- Release workflow: a `dry_run` dispatch input builds every gem without
  pushing to rubygems.org.

## [0.1.28] - 2026-12-24

### Added

- `Kaleidl::Profile#to_lml` (with `Kaleidl::Native.profile_to_lml`): the
  canonical LML serializer — the inverse of `Kaleidl.load_lml`, matching
  the pure-Ruby reference and kaleidl-ts `profileToLml`. Instance data
  round-trips from either realization, property order preserved.
- `Kaleidl::Label#global_value` alias for `reference` (the pure-Ruby
  reference's name), plus a README migration table for code moving from
  the pure 0.1.22 gem to this runtime.

### Changed

- Dependency floors raised: the build toolchain pins `magnus` 0.9.4 and
  `rb-sys` 0.9.130 (the gemspec's `rb_sys` floor `~> 0.9.130`).
- Core failures now raise the typed error hierarchy under
  `Kaleidl::Error` — `Kaleidl::ParseError`, `Kaleidl::ResolutionError`
  and `Kaleidl::SequenceExhaustedError` — mapped from the core's `Error`
  enum instead of plain `RuntimeError`, matching the pure-Ruby reference
  and the ports (messages carry the core text without a prefix).
- Release workflow: cross-build the Ruby 4.1 platform gems with the
  rb-sys-dock `docker-rake-compiler-dock-1.13` image (carrying the Ruby
  4.1.0 `RUBY_CC_VERSION` set); the cross-gem release list carries 4.1
  again.
- Release workflow: the Linux glibc platform gems are published as
  `x86_64-linux-gnu`, `aarch64-linux-gnu` and `arm-linux-gnu`
  (rake-compiler-dock's naming), alongside the unchanged `-linux-musl`
  gems. A bare `-linux` tag also matches musl hosts, so a musl install
  without its own gem would resolve to the glibc binary; `-linux-gnu`
  does not match musl, which falls back to its `-linux-musl` gem (or
  the source gem).
- CI: a macOS leg joins the rspec matrix, ubuntu carries Ruby
  3.2–4.1 (macos and windows keep the build-proof legs on 3.4/4.0), and a
  source-gem install smoke loads the extension on Ruby 4.1. Least-privilege
  `permissions`, per-PR concurrency and a Dependabot config
  (github-actions + bundler + cargo).

## [0.1.27] - 2026-12-22

### Added

- Ractor support: the extension calls `rb_ext_ractor_safe(true)` before
  defining its methods, so the loaders, `Engine#label`, sequence
  evaluation and the typed model classes work inside non-main Ractors.
  Specs cover loading and labeling in Ractors, shareable profiles
  shared across Ractors, concurrent Ractors and error propagation.

### Changed

- CI: Ruby 4.1 joins the rspec matrix (3.4, 4.0, 4.1; the Windows 4.1
  leg waits on a ruby/setup-ruby Windows build, and the cross-gem
  release list keeps 3.2–4.0 until rb-sys-dock ships 4.1 images).

## [0.1.26] - 2026-12-22

### Changed

- Fleet release 0.1.24 alignment: the native gem continues its own
  0.1.x line at 0.1.26 (no functional change; the release carries the
  kaleidl-py parsanol 1.8.19.1 requirement bump).

## [0.1.25] - 2026-12-22

### Changed

- Fleet release 0.1.23 alignment: the native gem continues its own
  0.1.x line at 0.1.25 (no functional change; the LML profile serializer
  shipped in the TypeScript port and the pure-Ruby reference).

## [0.1.24] - 2026-12-20

### Added

- `Kaleidl::Profile` and `Kaleidl::Instance`: the loaders return a typed
  profile instead of the loader Hash — `profile.instances` are `Instance`
  records (`name`, `type`, `properties`, `ref(key)`, `refs(key)`),
  `profile.style` and the `labeller` / `labeller_by_id` / `context` /
  `template` / `sequence` / `element` / `label` lookups plus the
  `labeller_names` / `context_names` / `template_names` /
  `sequence_names` listings; `Kaleidl::Engine.new` accepts the Profile
  directly.
- The native tier returns the typed objects directly:
  `Kaleidl::Native.load_profile` / `load_yaml` / `load_lml` build the
  `Kaleidl::Profile` of `Kaleidl::Instance` records and
  `Kaleidl::Native::Engine.label` returns `Kaleidl::Label` objects per
  element — no loader-Hash key access at the boundary
  (kaleidl/kaleidl-ruby#47).

### Changed

- The engine core pin moves to kaleidl-rs `decd268`: the sealed LML grammar
  artifact is re-vendored from the parsanol/grammars `ladl` flavor (the MN
  112 LADL labeling-profile realization), grammar `Ladl`, parsanol 1.8.18.2,
  artifact `sha256:96883b51d784aafc914a7cc1cfe0e5635382946a8ad27c972eb4370e5cb1d479`.

## [0.1.23] - 2026-12-19

### Changed

- Vectors synced to kaleidl-testsuite v0.1.9 (the
  `isa_syntax_label_style` profile pair); CI pins `TESTSUITE_REF` v0.1.9.
- Supersedes the pure-Ruby 0.1.22 gem on the shared `kaleidl` record,
  restoring the native 0.1.x API for `~> 0.1` consumers (kaleidl#81).

## [0.1.20] - 2026-12-18

### Added

- `Labeller.parent_separator`: the separator between the parent's
  hierarchical path and this labeller's own value, so figures and
  subfigures read "1-1", "1-1-1" while clauses stay dotted (the default
  is unchanged).
- The `parent-separator` vector set (`parent_separator_label_style`,
  `parent-separator-tree`); CI pins `TESTSUITE_REF` v0.1.8.

### Changed

- The engine core re-pins to kaleidl-rs f4194ae, which implements
  `parent_separator`.
- The engine core re-pins to kaleidl-rs 958b253, whose LML grammar
  allows whitespace and comments around `ref:` tokens.
- The engine core re-pins to kaleidl-rs 12600bd, whose LML grammar
  accepts integer array items.
- The engine core re-pins to kaleidl-rs b81782c, whose LML grammar
  limits the `definition` shorthand to the `definition` key.
- The engine core re-pins to kaleidl-rs 4b0a42e, whose LML grammar
  accepts negative integers (descending sequence increments, negative
  condition thresholds).
- The engine core re-pins to kaleidl-rs 9078f49, whose unified LML
  grammar artifact accepts the lutaml-lml `isa Type;` body statement
  form alongside the MN 112 `instance Name < Type` and `Type "Name"`
  headers.
- The engine core re-pins to kaleidl-rs ca9db5a: it enforces the
  MN 112 "Validation" rejection list in the profile loaders (wrong
  schema or missing/extra keys, duplicate instance names, unknown
  model types, malformed or unresolved references, YAML aliases or
  custom tags, repeated mapping keys) and loads the built-in
  sequences, format rules and default label vocabulary from the shared
  runtime-independent builtins.json (mn112-builtins/1).

## [0.1.19] - 2026-12-16

### Added

- `Labeller.hierarchical_separator` and the `%h` hierarchical-path
  placeholder (MN 112 "Hierarchical paths"): the separator written
  between a labeller's value and a descendant's value when the
  hierarchical path extends it (default `.`), and the placeholder
  rendering that path. A lettered-part scheme declares `" "` and gets
  the mixed ancestor join "A 1", "A 1.1".
- Vectors at kaleidl/kaleidl-testsuite v0.1.7 (the mixed-join-tree
  set); CI pins `TESTSUITE_REF` v0.1.7.

### Fixed

- The magnus extension re-pins the engine core to kaleidl-rs a8be967
  (the mixed-join core).
- The golden parity suite runs the newest vector sets — ledger-financial,
  i18n-sota and cldr-plurals — against the vendored vector snapshot.

## [0.1.18] - 2026-12-15

### Changed

- The Fluent catalog layer is the **rhoella engine** 0.3 (rubygems
  `rhoella` + its `rhoella-cldr` data package): selectors resolve
  exact matches first, then the CLDR cardinal plural category of an
  integer value under the catalog's reserved `_locale` (default
  "en"), then the default arm — the hand-rolled selector pre-pass and
  `Kaleidl::Plural` are deleted. Carried by the re-pinned engine core
  (kaleidl-rs 5210bcd, whose catalog layer delegates to the rhoella
  crate).
- The catalog nesting bound counts from the entry pattern — a
  six-message chain renders, a seventh refuses.
- Vectors at kaleidl/kaleidl-testsuite v0.1.6 (the cldr-plurals-tree
  set); CI pins `TESTSUITE_REF` v0.1.6.

## [0.1.16] - 2026-12-13

### Added

- `Kaleidl::ContentElement`: the typed content element the engine
  labels — `id`, `type`, `context` (alias `label_context`),
  `definition`, `number`, `children`, with `add_child` and a
  depth-first `Enumerable#each`. `Engine#label` accepts it natively
  (the magnus extension reads its attributes directly) and keeps
  accepting Hash trees for JSON-parsed documents (#21).

### Fixed

- The native extension loader anchors both `require` paths to
  `__dir__`: a checkout with only the flat `lib/kaleidl/kaleidl_ruby`
  no longer silently loads an installed platform gem's older
  extension through `$LOAD_PATH` (#19).

## [0.1.15] - 2026-12-13

### Changed

- The Fluent catalog semantics aligned with the core
  (metanorma/docs#25): an unknown variable renders the sigil literal
  `{$name}`, the labeller bindings render empty when unbound — carried
  by the re-pinned engine core (kaleidl-rs c81f3f7, 0.1.15).

## [0.1.14] - 2026-12-12

### Added

- `ChineseLedgerFinancialNumericSequence` (metanorma/docs#23), the
  financial-instrument form of the Chinese ledger numerals — 10 壹拾,
  11 壹拾壹, 105 壹佰零伍, 1010 壹仟零壹拾 — carried by the re-pinned
  engine core (kaleidl-rs bdcf7b4) over the 10^4-group CJK composer.

### Changed

- Vectors at kaleidl/kaleidl-testsuite v0.1.4 (the ledger-financial
  set); CI pins `TESTSUITE_REF` v0.1.4.

## [0.1.13] - 2026-12-12

### Added

- The fourteen amended built-in sequences, carried by the re-pinned
  engine core (kaleidl-rs a9d4444, the MN 112 amendments
  metanorma/docs#16 and #17): the enclosed numerals (`circled`,
  `parenthesized`, `cjk_circled`), the positional numeral systems
  (`thai`, `devanagari`, `bengali`, `khmer`, `lao`, `myanmar`,
  `extended_arabic`), the additive letter-numeral traditions
  (`armenian`, `georgian`, `ethiopic`) and the alteration-resistant
  Chinese `chinese_ledger` numerals. Each answers to its MN 112
  `...NumericSequence` class name and composes its traditional compound
  forms past 10.
- The testsuite's numerals-2 vector set (profile + document + expected
  labels), wired into the parity suite.
- A spec asserting the amended built-ins through the native engine: all
  fourteen at position 1, their compound forms at 11, and the labelled
  numerals-2 tree's own assignment values.

### Changed

- The engine core dependency is re-pinned to kaleidl-rs a9d4444 (was
  b1fb5d8); the vendored vectors are at kaleidl-testsuite v0.1.3.
- `TESTSUITE_REF` re-pinned to v0.1.3.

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
