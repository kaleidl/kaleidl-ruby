# kaleidl (Ruby)

[![ci](https://github.com/kaleidl/kaleidl-ruby/actions/workflows/ci.yml/badge.svg)](https://github.com/kaleidl/kaleidl-ruby/actions/workflows/ci.yml)
[![gem](https://img.shields.io/gem/v/kaleidl)](https://rubygems.org/gems/kaleidl)
[![license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Kaleidl computes every clause, annex, figure, table, note and list label
of your document from one declarative profile: describe once how your
document family counts, walk your content tree through the engine, and
read back every label and cross-reference string. The same profile gives
the same labels in Ruby, Python, Rust and TypeScript.

This gem is the Ruby runtime: a native extension
([magnus](https://github.com/matsadler/magnus)) over the Rust core in
[kaleidl-rs](https://github.com/kaleidl/kaleidl-rs). It implements MN 112,
the published specification for document labeling (LADL), and continues
the gem record of the original pure-Ruby implementation,
[kaleidl/kaleidl](https://github.com/kaleidl/kaleidl).

## Installation

```sh
gem install kaleidl
```

Prebuilt gems cover the major platforms (macOS, Linux, Windows, arm64 and
x86_64) — no Rust toolchain needed. On an unsupported platform the source
gem compiles the extension at install time.

Ruby 3.2 through 4.1 are supported. Every Ruby 4.1 binary is built against
Ruby 4.1.0 final, through the rake-compiler-dock 1.13.0 cross rubies.
Windows Ruby 4.1 made `rb_len_t` 64-bit, which magnus 0.9.4 could not
compile against (it cast lengths to 32-bit `c_long` there); the extension
builds against magnus 0.9.5, which uses `rb_len_t` on Ruby 4.1
(kaleidl/kaleidl-ruby#95).

## Usage

```ruby
require "kaleidl"

# A profile says how your documents count (see the guide and examples).
# `.yaml`/`.yml` load as YAML, anything else as LML.
profile = Kaleidl.load_profile("iso_iec_label_style.yaml")

# An element carrying a `context` declares where a labeling scope
# starts; descendants inherit the nearest one.
tree = Kaleidl::ContentElement.new(
  id: "doc", type: "document", context: "DocumentContext",
  children: [
    Kaleidl::ContentElement.new(
      id: "scope", type: "clause", context: "ClauseContext",
      children: [
        Kaleidl::ContentElement.new(
          id: "general", type: "subclause", context: "ClauseContext"
        )
      ]
    )
  ]
)

labels = Kaleidl::Engine.new(profile).label(tree).labels_by_element_id
labels["scope"].value      # => "1"
labels["scope"].reference  # => "Clause 1"
labels["general"].value    # => "1.1"
```

`value` is the label on the element; `reference` is how other elements
cite it. Nested sections chain through their parents (`1.1`, `A.1.2`, …),
and the label words switch language with a dictionary you pass to
`Kaleidl::Engine.new(profile, labels)`.

The same worked documents are run against every runtime on every change —
the labels are identical across platforms.

## Command line

`gem install kaleidl` puts `kaleidl` on PATH:

```sh
kaleidl label iso_iec_label_style.yaml document.json     # labels keyed by element id (JSON)
kaleidl label iso_iec_label_style.yaml document.json --format text
kaleidl label iso_iec_label_style.yaml document.json --format manifest  # every label's provenance
kaleidl label vocab-label-style.yaml vocab-tree.json --catalog labels-fr.json
kaleidl label-report anchors_label_style.lml label-report-tree.json  # rendered labels + anchors + errors (JSON)
kaleidl label-report anchors_label_style.lml label-report-tree.json --format text
kaleidl compile iso_iec_label_style.lml iso.kaleidl.json   # the cache form, no grammar to load
kaleidl label --compiled iso.kaleidl.json document.json    # identical labels, faster load
kaleidl verify iso_iec_label_style.yaml document.json --labels rendered.json  # audit rendered labels; exit 1 on drift
kaleidl diff old.yaml new.yaml document.json               # every differing label field and anchor
kaleidl lint-document document.json                        # the document lint, without a profile
kaleidl profile list                                      # the convention profile library (id, title, description)
kaleidl profile list --flavors                            # the 36 Metanorma flavor profiles
kaleidl profile list --json                               # the catalogue as a JSON array of {id, title, description}
kaleidl init ietf-rfc                                     # write a convention's LML source to stdout
kaleidl init legal --format yaml --out legal.yaml         # the YAML realization, to a file
kaleidl init --flavor iso                                 # write a Metanorma flavor profile's LML source
kaleidl init --flavor iso --format yaml --out iso.yaml    # the flavor's YAML realization, to a file
kaleidl to-lml iso_iec_label_style.yaml                  # the canonical LML realization
kaleidl validate iso_iec_label_style.yaml other.yaml     # load each profile; exit 1 on failure
kaleidl lint iso_iec_label_style.yaml                    # the profile lint; exit 1 on an error finding
kaleidl version                                          # gem version and engine version
```

A profile path ending in `.yaml`/`.yml` parses as YAML, anything else as
LML; with `--compiled` the path is a compiled profile (`kaleidl compile`)
instead. `profile list` prints a profile catalogue in catalogue order:
the convention profile library by default (or with `--conventions`) —
the testsuite's `data/conventions.json` (schema
`kaleidl-conventions/1`) embedded verbatim — with the seven conventions
`ietf-rfc`, `ieee-sa`, `legal`, `patents`, `academic`, `book` and
`markdown-docs`; or, with `--flavors`, the 36 Metanorma flavor profiles
embedded verbatim from the testsuite's `data/flavors.json` (schema
`kaleidl-flavors/1`) — the real label-style profiles the Metanorma
flavors ship. `--conventions` and `--flavors` are mutually exclusive.
Each profile is one `<id><TAB><title><TAB><description>` line (a flavor
description's line breaks collapsed to single spaces); `--json` prints a
JSON array of `{id, title, description}` entries instead. `init
CONVENTION` writes the convention's profile source to stdout — the LML
source by default, or its YAML realization with `--format yaml` — or to
`FILE` with `--out`; `init --flavor ID` does the same for a Metanorma
flavor profile (`init` takes either a convention argument or `--flavor`,
not both). An unknown convention or flavor exits 2 naming the valid ids;
the catalogues are available in Ruby through `Kaleidl::Conventions.all`
/ `.find(id)` / `.ids` and `Kaleidl::Flavors.all` / `.find(id)` /
`.ids` (each record carrying `id`, `title`, `description`, `lml` and
`yaml`, with `to_h`).

The document is the testsuite vectors' JSON shape: a `root`
element (or the bare element) with `id`, `type`, `context`,
`definition`, `number`, `target` and `children`. `label` prints the same
`{assignment, reference}` map `Kaleidl::Engine#label` returns;
`--format manifest` prints each label's full `Kaleidl::Label` record
instead — `hierarchical` (the ancestor-chain path), `sequence_value`,
`position`, `labeller_id` and `anchor` — keyed by element id in document
order, so a label can be read as the outcome of its labeller; `--catalog`
takes a host label catalog (MN 112 label catalog messages). Errors
print to stderr with the typed error's message and exit 1; usage errors
exit 2.

`label-report [--catalog FILE] [--compiled] [--format json|text]
PROFILE DOCUMENT` is the error-tolerant `kaleidl label`: it never fails
the whole run on a per-element error. `--format json` (the default)
prints the conformance report shape, as pretty JSON with a trailing
newline — `{labels, anchors, errors}`: the rendered labels keyed by
element id in document order (`{assignment, reference}`), their anchors
keyed by element id in document order, and the errors in document/plan
order (`{element, code, message}`, `element` null when the element has
no id or the failure is the run's planning). `--format text` prints one
`label<TAB>id<TAB>assignment<TAB>reference<TAB>anchor` line (empty
anchor cell when none) per labeled element, then one
`error<TAB>element<TAB>code<TAB>message` line per error (empty element
cell when unnamed). The command exits 0 even when `errors` is non-empty —
the report is the result; profile and document load failures exit 1 and
usage errors exit 2, as for `label`. `--catalog` and `--compiled` work as
for `label`.

`diff OLD_PROFILE NEW_PROFILE DOCUMENT` labels the document under both
profiles and reports every differing field per element id — `assignment`,
`reference`, `hierarchical` and `anchor`, in that order, only the fields
that differ. `--format text` (the default) prints one
`element<TAB>field<TAB>old<TAB>new` line per change (empty for a side
that labels no such element); `--format json` prints `{"changes":
[{"element":…, "field":…, "old":…, "new":…}]}`. Elements follow the new
profile's document order; ids only the old profile labels follow in the
old profile's order. The command exits 0.

`lint-document DOCUMENT` lints a content tree without a profile: every
element's missing id (`missing_element_id`, warning), duplicate id
(`duplicate_element_id`, error), self target (`self_target`, error) and
dangling target (`dangling_target`, error), in depth-first pre-order
with per-element findings in that fixed order. `--format text` (the
default) prints one `code<TAB>severity<TAB>element<TAB>message` line per
finding (empty element cell when the finding names none); `--format
json` prints the array of findings; `--format sarif` prints them as
SARIF 2.1.0 JSON (`Precono.to_sarif`). Findings do not change the exit
status.

`lint` reviews a profile before it ships, from the profile alone:
instances no path from the style reaches (`unreachable_instance`),
contexts no labeller labels in (`context_without_labeller`), labellers
without a template (`labeller_without_template`, an error), duplicate
labeller ids (`duplicate_labeller_id`) and sequences shadowing a built-in
(`sequence_shadows_builtin`), most severe first. Each finding names the
instance it is about and a message; `--format json` prints a
`{path: [findings]}` object; `--sarif` prints the findings as SARIF
2.1.0 JSON (`Precono.to_sarif`); an `error` finding exits 1.
`Kaleidl.lint(profile)` / `Profile#lint` return the findings as an array
of hashes, and `Kaleidl.lint_diagnostics(profile)` returns them as
`Precono::Diagnostic` values — classified `internal`, with the finding's
instance as the `kaleidl.instance` metadata and, for
`unreachable_instance`, a safe `fix` that deletes the instance at an
abstract `Location` naming it by `symbol`.

`verify` audits a document's numbering as rendered: it re-labels the
tree with the profile and compares the labels the document carries —
each element's `label` (or `kaleidl-assignment` / `kaleidl-reference`)
field, or a `{id: label}` map given with `--labels` (strings or
`{assignment, reference}` objects) — against what the profile produces.
Every differing element is reported as `changed`, `missing` (the
profile labels it, the document does not) or `unexpected` (the document
carries a label the profile does not give), with its `id`, the `found`
and `expected` label and the expected label's provenance (`labeller`,
`hierarchical`, `sequence_value`, `position`, and `anchor` when the
profile assigns one); `--format json` prints
`{ok, checked, drift}` instead. Any drift exits 1. `--catalog` and
`--compiled` work as for `label`.

## Anchors, document lint and error-tolerant labeling

A labeller may declare an optional `anchor` inline template pattern
(`anchor = "clause-%h"` in LML, `anchor: "clause-%h"` in YAML). It uses
the same placeholder syntax and renderer as label templates — with
`%self` bound to the element's rendered local label — and assigns each
labeled element an anchor. Anchors are unique per document: the first
occurrence keeps the rendered string and collisions take `-2`, `-3`, …
in document order. An anchor that renders empty (or a labeller without
`anchor`) assigns none. Every `Kaleidl::Label` carries `anchor` (also
in the manifest output), `engine.anchors_by_element_id` is keyed like
`labels_by_element_id`, and `relabel` recomputes anchors so the
incremental result equals a fresh label of the edited tree.

`Kaleidl.lint_document(tree)` lints a content tree without a profile —
`missing_element_id` (warning), `duplicate_element_id`, `self_target`
and `dangling_target` (errors) in depth-first pre-order, per element in
that order — returning an array of frozen `Kaleidl::DocumentFinding`
values (`code`, `severity`, `element` — nil when the finding names none
— and `message`, readable as attributes or as Symbol/String keys, with
`#diagnostic`). `Kaleidl.document_lint_diagnostics(findings)` maps them
to Precono diagnostics — the codes `KALEIDL_MISSING_ELEMENT_ID`,
`KALEIDL_DUPLICATE_ELEMENT_ID`, `KALEIDL_SELF_TARGET` and
`KALEIDL_DANGLING_TARGET`, the finding's severity and message, and the
`kaleidl.element` extension attribute when present; findings name
content elements, not profile state, so the diagnostics are classified
`public`.

`Kaleidl::Engine#label_report(tree)` labels without failing the whole
run on a per-element error and returns a `Kaleidl::LabelReport` with the
partial `result` — a `Kaleidl::Result` exposing `labels_by_element_id`
and `anchors_by_element_id` (the report delegates both) — and the
`errors`, an array of `Kaleidl::LabelError`s (`element`, `code`,
`message`) in document order. A planning failure yields an empty result
and one element-less error; otherwise each failing element is omitted
from the result and rendering continues for the rest, producing the
same result as `label` when no errors occur.
`Kaleidl.label_error_diagnostics(errors)` (or `LabelError#diagnostic`)
maps a failure onto its `KALEIDL_*` Precono diagnostic with the
`kaleidl.element` extension attribute; `LabelReport#diagnostics` does
the same for every error.

The label manifest is the provenance behind each label: `Label#manifest`
is the string-keyed record `{assignment, reference, hierarchical,
sequence_value, position, labeller_id, anchor}` (optional members null
when absent); `Engine#manifest` and `LabelReport#result.manifest` are
the same records keyed by element id in document order (elements
without a non-empty id are omitted; a repeated id keeps its first
position and takes the last label), and `#manifest_json` prints them as
pretty JSON with a trailing newline — the same bytes the core's
`manifest_json` and the testsuite's manifest expectations carry. All
manifest values are frozen and Ractor-shareable; before any run the
manifest is empty (`{}` / `"{}\n"`).

## Compiled profiles

Parsing the LML realization runs the grammar — the slowest phase of a
cold run (about 100× a compiled load in the core's `bench` table). A
profile that does not change between runs is compiled once and loaded
without the grammar (kaleidl/kaleidl-rs#86):

```ruby
bytes = profile.to_compiled                # or Kaleidl.profile_to_compiled(profile)
again = Kaleidl.load_profile_compiled(bytes)
again == profile                           # => true
```

The form is the core's — a `kaleidl-profile-compiled/1` envelope beside
the instance list, the same bytes in every runtime — and loading it
refuses a foreign schema tag and anything the loaders refuse (a
duplicate name, an unresolved `{ref:}`), so a stale or hand-edited
cache never labels differently from its source.

## Asciidoctor numbering

`kaleidl/asciidoctor_numbering` is an Asciidoctor extension that numbers a
document from an MN 112 profile — sections as clauses and subclauses,
appendices as annexes, `[preface]` sections as unnumbered front matter
(an Introduction's subclauses number 0.1, 0.2), `[bibliography]` entries
as bibliography items, figures, tables, examples, notes and lists —
replacing Asciidoctor's own counters, captions and xref text.
`asciidoctor` is a development dependency of this repository, never a
dependency of the gem: require the file where Asciidoctor is installed.

In code:

```ruby
require "kaleidl/asciidoctor_numbering"

registry = KaleidlAsciidoctor.registry("iso_iec_label_style.yaml")
Asciidoctor.convert(source, extension_registry: registry)
```

From the command line, name the profile with the `kaleidl-profile`
document attribute (a path relative to the document):

```sh
asciidoctor -r kaleidl/asciidoctor_numbering \
  -a kaleidl-profile=iso_iec_label_style.yaml document.adoc
```

Run Asciidoctor with `:sectnums:` off: the adapter prefixes the section
titles with the profile's assignment (`1 Scope`, `1.1 General`,
`Annex A Extra`), replaces the block captions with the assignment
(`Figure A.1.`, `Table 1.`), sets `kaleidl-assignment` and
`kaleidl-reference` attributes on every labelled node, and renders
`<<id>>` xrefs with the target's reference label (`Clause 1`, `1.1`,
`Annex A`). `KaleidlAsciidoctor.rows(document)` lists the labels as
`[kind, id, assignment, reference]` rows.

What Asciidoctor's own numbering cannot express — and the profile can,
which is why the adapter exists:

- the sequence a number comes from and its format (Roman, alphabetic,
  CJK, ledger numerals, custom `CharacterSequence` expansions);
- the labeller and context chain that produced a label (which context
  declared it, the hierarchical path, the position);
- conditional templates (`element_count_gt` … — `NOTE` vs `NOTE 1`);
- per-language designation wordings through the Fluent catalog
  (`Clause` / `Article` / `Paragraphe`);
- the reference form distinct from the assignment (`Clause 2, NOTE` for
  a note; term words on first-level references only: `Clause 1` but
  bare `1.1`);
- the label provenance record (`kaleidl label --format manifest`), so a
  rendered document can be audited.

## Integrations

- **Metanorma** — a Metanorma-style standard numbered end to end by the
  Asciidoctor adapter:
  [`examples/metanorma_style/`](examples/metanorma_style/) holds a
  Metanorma-flavoured document (Foreword, Introduction, numbered clauses
  and subclauses, terms and definitions, figures, tables, notes,
  examples, annex, bibliography), the ISO/IEC profile it is numbered
  with, the runner that prints the labels and the xref substitution, and
  the note on how a Metanorma processor could delegate clause, annex,
  figure and table numbering to the adapter. This is a demonstration
  harness in this gem, not a change to Metanorma; the website's
  integrations page will link the example once published.

## Working with profiles

The loaders return a `Kaleidl::Profile` — the profile's instance table as
typed `Kaleidl::Instance` records (`name`, `type`, `properties`), with the
named lookups the fleet's runtimes and ports expose:

```ruby
profile = Kaleidl.load_profile("iso_iec_label_style.lml")

profile.instances                    # => [Kaleidl::Instance, ...]
profile.instance("ClauseLabeller")   # => the instance by name (or nil)
profile.style                        # => the LabelStyle instance
profile.labeller("ClauseLabeller")   # => Labeller / LabelContext / LabelTemplate / ...
profile.labeller_by_id("clause_labeller")
profile.context("DocumentContext")
profile.template("ClauseLabelTemplate")
profile.sequence("DecimalNumericSequence")
profile.element("..."), profile.label("...")
profile.labeller_names, profile.context_names,
profile.template_names, profile.sequence_names
profile.to_lml                       # => the canonical LML document

labeller = profile.labeller("ClauseLabeller")
labeller.properties["id"]            # => "clause_labeller"
labeller.ref("sequence")             # => "DecimalNumericSequence" (unwraps ref:)
labeller.refs("template")            # => ["ClauseLabelTemplate"]
```

`profile.to_lml` writes the loaded profile back to canonical LML
(`instance Name < Type { ... }` headers, `ref:(Name)` references,
quoted strings, inline blocks and prose definitions); the output parses
back to the same instance data.

`Kaleidl::Engine.new(profile)` takes the `Profile` directly.

Loaded data is read-only: a `Profile` and its `Instance` records are
frozen values (so they are Ractor-shareable — see below); `properties`
Hashes are frozen too, and `to_h` hands back a fresh Hash whenever you
need to edit a copy.

A runnable quickstart lives in [`examples/quickstart.rb`](examples/quickstart.rb).

## Migrating from the pure-Ruby reference (0.1.22)

The `kaleidl` gem record continues from the pure-Ruby implementation
([kaleidl/kaleidl](https://github.com/kaleidl/kaleidl), through 0.1.22)
into this native runtime from 0.1.23. The module loaders, `Profile` and
`to_lml` keep their names; where the shape changed:

| Pure-Ruby 0.1.22 | Native 0.1.23+ |
| --- | --- |
| `Kaleidl::ProfileLoader.load_lml(source)` | `Kaleidl.load_lml(source)` |
| `Kaleidl::ProfileLoader.load_yaml(source)` | `Kaleidl.load_yaml(source)` |
| `Kaleidl::ProfileLoader.load_file(path)` | `Kaleidl.load_profile(path)` |
| `Kaleidl::Runtime::Engine.new(profile, labels: dict)` | `Kaleidl::Engine.new(profile, labels)` |
| `engine.result.labels_by_element_id` | `engine.labels_by_element_id` (alias `labels`) |
| `engine.result.anchors_by_element_id` | `engine.anchors_by_element_id` |
| `engine.result` | `engine.labels_by_element_id` / `engine.anchors_by_element_id`; `Engine#label_report` returns a `LabelReport` whose `result` is a `Result` |
| `engine.result.manifest` / `manifest_json` | `engine.manifest` / `engine.manifest_json` (or `report.result.manifest` / `manifest_json`) |
| `Kaleidl::Runtime::LabelReport` / `LabelError` | `Kaleidl::LabelReport` / `Kaleidl::LabelError` |
| `Kaleidl::Runtime::Resolver` / `Result` | not exposed; `Engine#label` returns the element-id → `Label` map |
| typed models (`Kaleidl::LabelStyle`, `Labeller`, …) | `Kaleidl::Instance` (`name`, `type`, `properties`) with `ref` / `refs` |
| `profile.style`, typed lookups, `*_names` | same; plus `profile.instances` |
| `label.global_value` | `label.reference` (with `global_value` alias) |
| `label.content_element` | not carried on the native `Label` struct |
| `Profile#to_lml` | `Profile#to_lml` |
| `Kaleidl::Sequences.value_for(sequence, position, lookup:)` | `Kaleidl.sequence_value(sequence, position, lookup)` |
| `Kaleidl::Sequences::Registry.lookup(name)` | `Kaleidl.lookup_sequence(name)` |

`Kaleidl::ContentElement` and the `Kaleidl::Error` / `ParseError` /
`ResolutionError` / `SequenceExhaustedError` hierarchy are the same in
both. The pure gem also gained `Kaleidl.load_lml` / `Kaleidl.load_yaml`
and a `Label#reference` alias so code written for the native runtime
loads unchanged there.

## Profile validation

`Kaleidl.load_yaml` and `Kaleidl.load_lml` enforce the MN 112
"Validation" clause: a realization is rejected at load for invalid
syntax, a wrong or missing `schema` or required key, duplicate instance
names, unknown model types, malformed or unresolved `{ref:}` references,
YAML aliases or custom tags, and repeated mapping keys.

Failures raise the typed hierarchy under `Kaleidl::Error`:
`Kaleidl::ParseError` (unparseable or malformed documents),
`Kaleidl::ResolutionError` (undefined instances or sequences) and
`Kaleidl::SequenceExhaustedError` (a sequence past its end).

## Ractors

The gem's Ractor safety follows a Context split: global read-only content
— the Rust core's built-in tables and the sealed grammar artifact compiled
into the extension, and every value the API returns (profiles, labels,
sequence specs) — is shared, while the operating state lives in a
per-Ractor Context that is not shared unless you explicitly make it
shareable and it is safe to share.

### The Context

`Kaleidl::Context` is the operating state of a run: the sequence registry —
the core's built-in MN 112 declarations plus the sequence specs registered
into the Context — and the engine builder that reads it. A Context is
complete on its own and can be created and used inside any Ractor.
`Kaleidl.context` keeps the calling Ractor's default Context, and the
module-level API delegates to it; every operation accepts an explicit
`context:` to use another one:

```ruby
ctx = Kaleidl::Context.new
ctx.register_sequence(
  "MySequence",
  { "type" => "NumericSequence", "properties" => { "format" => "roman_upper" } },
)
ctx.lookup_sequence("MySequence")  # => { "type" => ..., "properties" => ... }
ctx.sequence_value("MySequence", 4)  # => "IV"
Kaleidl.sequence_value("MySequence", 4)  # raises Kaleidl::ResolutionError:
                                         #   not in the default context
Kaleidl.sequence_value("MySequence", 4, nil, context: ctx)  # => "IV"
Kaleidl.load_lml(source, context: ctx)  # => Kaleidl::Profile
```

A Context's registry is independent of every other Context's, and its
registered specs are frozen copies the Context owns. Nothing registered in
one Ractor's default Context is visible in another; a Context crosses a
Ractor boundary only when you make it shareable
(`Ractor.make_shareable(ctx)` freezes it read-only).

The default Context is one object for the whole Ractor: the store is
Ractor-local (`Ractor.current[]`), so the Ractor's threads and fibers —
every `Enumerator` step included — see the same `Kaleidl.context`. A
Context is not synchronized, so register its sequences before spawning
threads, or hand a thread its own `Kaleidl::Context` through `context:`.

### What is shared

The extension registers itself Ractor-safe (`rb_ext_ractor_safe(true)`)
before defining its methods and holds no process-global mutable state: the
loaders, `Engine#label`, sequence evaluation and the typed model classes
are pure functions of their arguments and work inside non-main Ractors. The
autoload tree is resolved in the main Ractor at load (`Kaleidl.warm!`), so
a fresh Ractor runs the public API with no setup or publish step.

Every value the API returns is frozen, Ractor-shareable read-only content:
a loaded `Profile` with its `Instance` records, a run's labels and
anchors (the `Label` records, the `labels_by_element_id` and
`anchors_by_element_id` Hashes, a `LabelReport` and its `Result`), the
sequence specs from `lookup_sequence`, and the `sequence_value` / `to_lml` / `version`
strings. Load a profile once and hand the same object to every worker —
no copy, no `make_shareable` step. A `ContentElement` tree (or a Hash
tree) is a mutable builder: make it shareable before handing it to a
Ractor.

```ruby
profile = Kaleidl.load_lml(source)
tree = Ractor.make_shareable(
  { "id" => "doc", "type" => "document", "context" => "DocumentContext",
    "children" => [{ "id" => "c1", "type" => "clause", "context" => "ClauseContext" }] },
)
ractor = Ractor.new(profile, tree) do |p, t|
  Kaleidl::Engine.new(p).label(t).labels_by_element_id
end
labels = ractor.respond_to?(:value) ? ractor.value : ractor.take
labels["c1"].value  # => "1" (`value` on Ruby 4.0+, `take` before)
```

### Dependencies

The gem declares one dependency, `rb_sys` (`~> 0.9.130`), which drives the
extension build through `extconf.rb` (install time); no library code loads
it at runtime. The compiled extension (magnus/rb-sys over the kaleidl-rs
core) is stateless and shared read-only; the rest is the Ruby standard
library. Nothing else runs inside a worker Ractor.

## Verifying releases

Every release is tagged, has a GitHub Release, is published through Trusted
Publishing, carries a signed checksum manifest, and is attested:

- **Tag and GitHub Release**: each published version carries an annotated
  `v<version>` tag on its release commit and a GitHub Release whose notes
  are that version's section of [`CHANGELOG.md`](CHANGELOG.md). Both are
  created by the `release` workflow with `GITHUB_TOKEN` after the gems are
  pushed. To create or refresh the release for an existing tag:

  ```sh
  gh workflow run release-notes.yml -f tag=v<version>
  ```

- **Signed checksum manifest**: each release carries `SHA256SUMS` — the
  SHA-256 digest of every gem published for the version (the source gem
  and each platform gem, read from the RubyGems versions API) — and
  `SHA256SUMS.sigstore.json`, its keyless Sigstore bundle. The `sign`
  job of the `release` workflow signs the manifest with `cosign
  sign-blob` under the workflow's GitHub OIDC identity and attaches both
  files. Download and verify them, then check the gems you downloaded:

  ```sh
  gh release download v<version> -p 'SHA256SUMS*'
  cosign verify-blob \
    --bundle SHA256SUMS.sigstore.json \
    --certificate-identity-regexp '^https://github.com/kaleidl/kaleidl-ruby/' \
    --certificate-oidc-issuer https://token.actions.githubusercontent.com \
    SHA256SUMS
  sha256sum -c SHA256SUMS --ignore-missing
  ```

  The listed digests are the ones RubyGems serves (`sha` in
  `https://rubygems.org/api/v1/versions/kaleidl.json`), so each row can
  also be compared with the gem's page on rubygems.org. To backfill the
  assets of an existing release, dispatch the workflow from main:

  ```sh
  gh workflow run sign-release.yml -f tag=v<version>
  ```

- **RubyGems attestations**: `gem push` on RubyGems 4.1+ signs each pushed
  gem automatically with Sigstore; the attestations are listed at
  `https://rubygems.org/api/v1/attestations/kaleidl-<version>.json`.
- **GitHub artifact attestations**: the built gems and a CycloneDX SBOM carry
  build-provenance and SBOM attestations signed by GitHub Actions. Each
  release also carries `kaleidl-<version>.intoto.jsonl`, the concatenated
  attestation bundles downloaded with `gh attestation download` for every gem
  published for the version (a gem with no attestation is reported and
  skipped by `sign-release.yml`). Download the bundles and verify a gem,
  online or offline against the asset:

  ```sh
  gh release download v<version> -p 'kaleidl-*.intoto.jsonl'
  gh attestation verify kaleidl-<version>.gem --repo kaleidl/kaleidl-ruby
  gh attestation verify kaleidl-<version>.gem --repo kaleidl/kaleidl-ruby \
    --bundle kaleidl-<version>.intoto.jsonl
  gh attestation verify kaleidl-<version>-<platform>.gem --repo kaleidl/kaleidl-ruby \
    --predicate-type https://cyclonedx.org/bom
  ```

## Links

- [Playground](https://www.kaleidl.org/playground) — try a profile in the browser
- [Performance](https://www.kaleidl.org/performance) — cross-runtime timings over the testsuite vectors
- [Explainable labels](https://www.kaleidl.org/labels/explained) — the provenance behind every label
- [Guide](https://www.kaleidl.org/guide) — write your first profile
- [Examples](https://github.com/kaleidl/kaleidl-testsuite) — shared profiles and worked documents

## License

MIT — see [LICENSE](LICENSE).
