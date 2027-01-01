# Contributing to kaleidl-ruby

This gem is the Ruby runtime: a [magnus](https://github.com/matsadler/magnus)
extension over the Rust core, published as `kaleidl` on rubygems and
continuing the gem record of the
[original pure-Ruby implementation](https://github.com/kaleidl/kaleidl).

## Where behavior changes start

The conformance reference is the Rust core,
[kaleidl-rs](https://github.com/kaleidl/kaleidl-rs): a change to labeling
behavior lands there first, with the vectors that pin it, and then flows
out to the runtimes. This repository consumes the core as a pinned git
revision and carries only what is its own — the binding in `ext/kaleidl`,
the loader, and the Ruby surface. A labeling difference against the core
is a conformance failure, not a behavior to add here.

## Development

Ruby 3.1 or newer, plus a Rust toolchain to build the extension:

```sh
bundle install
bundle exec rake compile   # build the magnus extension (rb-sys task)
bundle exec rspec          # the parity + surface suite
```

CI runs the same three steps on Ubuntu and Windows, with a different Rust
target on the Windows leg. Development dependencies go in the `Gemfile`,
never in the gemspec: consumers of the published gem must not resolve
them.

## Shared examples

Profiles and worked documents live in
[kaleidl-testsuite](https://github.com/kaleidl/kaleidl-testsuite),
published as `v`-prefixed tags. `vectors/` here is a vendored snapshot at
one pinned tag, and CI diffs it against that tag (`TESTSUITE_REF` in
`.github/workflows/ci.yml`) before running the suite. Never hand-edit it —
re-vendor from the testsuite and bump the pin deliberately. The flow runs
one way: the core's bins generate and verify the maps, the testsuite
publishes the snapshot, this repository vendors it. See the
[testsuite README](https://github.com/kaleidl/kaleidl-testsuite#sync).

## Releases

The fleet shares one release line: the core crate and the Python and
TypeScript ports carry the fleet number, and this native gem continues
its own version sequence on the same release. The maintainer sets the
number and bumps `lib/kaleidl/version.rb`, `ext/kaleidl/Cargo.toml` and
`Cargo.lock` in a PR together with the changelog entry. Publishing goes
through the `release` workflow (`workflow_dispatch`), which cross-builds
the platform gems and pushes them to rubygems.org via Trusted Publishing.
After the push it creates the annotated tag `v<version>` on the release
commit and a GitHub Release whose notes are the version's section of
`CHANGELOG.md` (both with `GITHUB_TOKEN`, so they do not chain-trigger
other workflows; the version must have a `CHANGELOG.md` section). To
backfill a GitHub Release for an existing tag, dispatch `release-notes.yml`
with `-f tag=v<version>`. Never publish by hand and never pick a version
number unasked.

## Docs

The guide and the playground live on
[www.kaleidl.org](https://www.kaleidl.org); the README here stays short
and links there.

## Pull requests

- Every change arrives as a pull request; nothing lands on `main` by
  direct commit.
- CI must be green before merge, on both platform legs.
- Keep a pull request to one concern.
- Commits carry their human author only — no tool attribution trailers.

## Code of Conduct

Participation in this project is governed by the [Code of Conduct](CODE_OF_CONDUCT.md).
Report unacceptable behavior to open.source@ribose.com.

## Issues and discussions

Use the issue templates for bug reports, feature requests and
conformance-vector proposals. Questions and ideas are welcome in
[Discussions](https://github.com/kaleidl/kaleidl-ruby/discussions).
