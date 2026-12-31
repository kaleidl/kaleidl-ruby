# Metanorma-style standard numbered by the Asciidoctor adapter

A runnable downstream integration example: a compact Metanorma-flavoured
standard numbered end to end by `KaleidlAsciidoctor` — the Asciidoctor
numbering adapter shipped in this gem
([`lib/kaleidl/asciidoctor_numbering.rb`](../../lib/kaleidl/asciidoctor_numbering.rb)).

This is a demonstration harness in this gem, not a change to Metanorma:
no Metanorma gem is loaded or modified.

## What is here

| File | What it is |
| --- | --- |
| [`document.adoc`](document.adoc) | A Metanorma-style standard in plain AsciiDoc — header (`:doctype: standard`, `:docnumber:`, `:edition:`), Foreword and Introduction, numbered clauses and subclauses, a Terms and definitions clause, figures and tables with `[#fig-…]` / `[#tab-…]` ids and captions, notes, an example, a list, an annex (`[appendix]`), a bibliography (`[bibliography]`) and a footnote. |
| [`profile.yaml`](profile.yaml) | The ISO/IEC label style profile, copied from the vendored testsuite profile (`vectors/profiles/iso_iec_label_style.yaml`, kaleidl-testsuite v0.1.10) with a provenance header. It defines the clause, annex, figure, table, note, example, list, footnote and bibliography labellers. |
| [`metanorma_style.rb`](metanorma_style.rb) | Runs `KaleidlAsciidoctor::Numbering#process` over the document and prints every label as its assignment and reference forms, the section titles after numbering, and the cross-reference paragraph with its `<<id>>` xrefs rewritten to the profile's reference labels. |

## Run it

From the repository root:

```sh
ruby -Ilib examples/metanorma_style/metanorma_style.rb
```

`bundle exec ruby -Ilib examples/metanorma_style/metanorma_style.rb` also
works. The runner prints:

- the labels written back to the document (kind, id, assignment,
  reference) — e.g. `section scope 1 Clause 1`, `section
  principles-overview 4.1 4.1`, `image fig-workflow Figure 1 Figure 1`,
  `table tab-parameters Table 1 Table 1`, `section annex-a Annex A
  Annex A`, `section annex-a-budget A.1 Clause A.1`, `list_item [1] [1]`;
- the section titles with the profile's assignment prefixed (`1 Scope`,
  `4.1 Overview`, `Annex A Example of an uncertainty budget`, `A.1 Budget
  for a 10 kg weight`), with the Foreword, Introduction (its subclause
  numbered `0.1`) and Bibliography left unnumbered;
- the source paragraph of `<<scope>>`, `<<terms-and-definitions>>`,
  `<<principles-overview>>`, `<<fig-workflow>>`, `<<tab-parameters>>`,
  `<<annex-a>>`, `<<annex-a-budget>>`, `<<intro-purpose>>` and the HTML it
  renders to — `<a href="#scope">Clause 1</a>`, `<a
  href="#principles-overview">4.1</a>`, `<a href="#fig-workflow">Figure
  1</a>`, `<a href="#annex-a">Annex A</a>`, `<a
  href="#annex-a-budget">Clause A.1</a>`, `<a href="#intro-purpose">0.1</a>`,
  …

The document also carries `:kaleidl-profile: profile.yaml` — the
document attribute the global `KaleidlAsciidoctor.register!` form reads
(see the gem README); the runner above uses the explicit
`KaleidlAsciidoctor.registry(profile)` form.

## How a Metanorma processor could delegate numbering

A Metanorma flavour (standoc for the AsciiDoc → XML stage, isodoc for
XML → HTML/PDF/DOCX) decides clause, annex, figure and table numbering
during its Asciidoctor conversion: the AsciiDoc document is parsed into
a tree, the processor walks that tree to assign numbers and captions,
and the converter carries them into the XML/XML-derived formats. That is
the same point in the pipeline the kaleidl adapter hooks:

- **`KaleidlAsciidoctor::Numbering`** is an Asciidoctor Treeprocessor:
  after parsing and before conversion it builds the kaleidl content tree
  from Asciidoctor blocks (`sections` as clauses/annex clauses, `[preface]`
  as unnumbered front matter with an Introduction's subclauses numbered
  `0.1`, `[bibliography]` entries as bibliography items, `[appendix]` as
  annexes, image blocks as figures, tables as tables, NOTE admonitions as
  notes, example blocks as examples, lists as lists), calls
  `Kaleidl::Engine#label` with the profile, and writes the results back:
  `kaleidl-assignment` / `kaleidl-reference` attributes on every labelled
  node, the assignment prefixed to section titles, and the assignment
  replacing block captions.
- **`KaleidlAsciidoctor::XrefLabels`** is a Postprocessor that rewrites
  the text of each `<<id>>` anchor to the target's `reference` label
  (`Clause 1`, `4.1`, `Annex A`, `Clause A.1`, `[1]`) using the labels
  the Treeprocessor recorded. A Metanorma processor would call the engine
  at the Treeprocessor stage and resolve its xrefs through the same
  reference map in its own converter.
- **`KaleidlAsciidoctor.registry(profile)`** registers both processors
  for a document; a Metanorma flavour would ship the profile path rather
  than hard-code numbering in a converter.

The prerequisite on the flavour's side is a kaleidl profile: a
declarative description of how the flavour counts (sequences, labellers,
contexts, templates, and the reference form of each element — e.g. the
ISO/IEC profile here, or GB/T 1.1 and JIS on the same engine). The
profile is the single source of truth the rubies, Python, Rust and
TypeScript runtimes share. A flavour without a profile can still call
the engine over its own content tree, but delegating to this adapter
starts with shipping the profile and mapping the flavour's AsciiDoc
constructs to its element vocabulary.

What the adapter maps today are block elements. Inline footnotes (the
document carries one, rendered by Asciidoctor), formulas, subfigures and
terminological-entry notes exist in the profile's vocabulary but are not
mapped from Asciidoctor by this adapter; a full Metanorma processor would
map them in its own tree walk. Rendering this document with the stock
Asciidoctor HTML5 converter also keeps Asciidoctor's own `Appendix A:`
caption in front of the adapter's `Annex A` title; a Metanorma processor
renders through isodoc, which uses the profile's label.
