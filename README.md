# kaleidl (Ruby runtime)

The kaleidl Ruby runtime: the **MN 112 (LADL) labeling engine** through a
magnus extension over the [kaleidl-rs](https://github.com/kaleidl/kaleidl-rs)
core. The gem is published as **`kaleidl`** on
[rubygems.org](https://rubygems.org/gems/kaleidl) — the bare-name record
continues from the pure-Ruby reference's 0.1.x line; 0.2.0 is the
magnus-backed native runtime.

Every behavior (profile loading, tree walking, template rendering,
sequence evaluation) lives in the pinned kaleidl-rs core; the Rust
extension in `ext/kaleidl/` is a thin FFI shell that converts between
Ruby values and the core's data model, and the `lib/` layer wraps it in
Ruby-idiomatic classes.

## Installation

```ruby
gem "kaleidl"
```

The gem compiles the Rust extension at install time (rb-sys); a Rust
toolchain is required.

## Usage

```ruby
require "kaleidl"

# Profile loading — .yaml/.yml parse as YAML, anything else as LML;
# the returned Hash is { "instances" => [ { "name" =>, "type" =>,
# "properties" => } ] }.
profile = Kaleidl.load_profile("iso_iec_label_style.yaml")

# Labeling — walk a content tree; read each element's label.
tree = {
  "id" => "doc-1", "type" => "std-document",
  "children" => [
    { "id" => "sec-1", "type" => "clause", "context" => "std-clause" }
  ]
}
engine = Kaleidl::Engine.new(profile).label(tree)
engine.labels_by_element_id
# => { "doc-1" => #<Kaleidl::Label value: "1", reference: "1", ...>,
#      "sec-1" => #<Kaleidl::Label value: "1.1", ...> }

# Sequences — by registry name, or by spec Hash; an optional lookup
# table (the profile-declared sequence specs) is consulted before the
# builtin MN 112 registry.
Kaleidl.sequence_value("RomanUpperNumericSequence", 2)  # => "II"
Kaleidl.lookup_sequence("AlphaUpperNumericSequence")     # => spec Hash

# The raw extension surface is available as Kaleidl::Native
# (load_profile / load_yaml / load_lml, Engine.label, sequence_value,
# lookup_sequence, version).
```

## Vector parity

The `vectors/` directory is vendored byte-exact from
[kaleidl-testsuite](https://github.com/kaleidl/kaleidl-testsuite)
(`v0.1.1`); CI clones the tag and `diff -r`-gates the vendored copy,
then the RSpec suite reproduces every expected labels map byte-exact
over `{value, reference}` — the same golden parity the other runtimes
drive. Reference: `TESTSUITE_REF` in `.github/workflows/ci.yml`.

## Development

```sh
bundle install
bundle exec rake compile   # cargo-builds ext/kaleidl → lib/kaleidl/kaleidl_ruby.so
bundle exec rspec
```

## Release

`release.yml` is dispatch-only and tokenless: it publishes via
rubygems.org Trusted Publishing (OIDC) against the publisher registered
on the `kaleidl` gem record (repo `kaleidl/kaleidl-ruby`, workflow
`release.yml`, blank environment).

## License

MIT — see [LICENSE](LICENSE).
