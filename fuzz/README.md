# Fuzzing

The LML parser — `Kaleidl.load_lml`, the MN 112 LML front end of the
kaleidl-rs core behind the magnus extension — is fuzzed with
[ruzzy](https://github.com/trailofbits/ruzzy) (libFuzzer).

| Path | What |
| --- | --- |
| `fuzz/fuzz_lml_parse.rb` | The ruzzy harness: feeds arbitrary bytes to `Kaleidl.load_lml` |
| `.clusterfuzzlite/Dockerfile` | ClusterFuzzLite builder image: OSS-Fuzz `base-builder-ruby` plus the pinned Rust toolchain (1.100.0) that builds the magnus extension |
| `.clusterfuzzlite/build.sh` | Builds and installs the gem from the checkout, packs it with ruzzy into `$OUT/fuzz-gem`, and writes the `$OUT/fuzz_lml_parse` wrapper |
| `.clusterfuzzlite/project.yaml` | ClusterFuzzLite metadata (`language: ruby`, libFuzzer, address) |
| `.github/workflows/fuzz.yml` | Nightly scheduled (and manual) ClusterFuzzLite run |

## The target

`fuzz_lml_parse.rb` passes each input to `Kaleidl.load_lml` as UTF-8. The
parser is expected to reject arbitrary input, so the harness rescues only
those rejections:

- `Kaleidl::ParseError` — the input is not a valid LML profile;
- `Kaleidl::ResolutionError` — the profile parses but references an
  undefined instance;
- `EncodingError` — the bytes are not valid UTF-8 (the Ruby ⇄ Rust string
  conversion refuses them).

Any other exception, Rust panic or crash propagates to libFuzzer and is
reported as a finding. A panic or segfault found this way is a bug in the
parser or its bindings, not an input to rescue.

## Running locally

Install the gem and ruzzy, then launch the harness with ruzzy's preloaded
ASAN + libFuzzer runtime:

```sh
gem install kaleidl ruzzy
export ASAN_OPTIONS="allocator_may_return_null=1:detect_leaks=0:use_sigaltstack=0"
LD_PRELOAD="$(ruby -e 'require "ruzzy"; print Ruzzy::ASAN_PATH')" \
  ruby fuzz/fuzz_lml_parse.rb -max_total_time=60
```

Pass a corpus directory to build on saved inputs, or a `crash-*` file to
reproduce a finding:

```sh
LD_PRELOAD="$(ruby -e 'require "ruzzy"; print Ruzzy::ASAN_PATH')" \
  ruby fuzz/fuzz_lml_parse.rb corpus/
LD_PRELOAD="$(ruby -e 'require "ruzzy"; print Ruzzy::ASAN_PATH')" \
  ruby fuzz/fuzz_lml_parse.rb crash-<hash>
```

To fuzz the checkout instead of the installed gem, build the extension
first and put `lib` on the load path:

```sh
bundle install
bundle exec rake compile
LD_PRELOAD="$(ruby -e 'require "ruzzy"; print Ruzzy::ASAN_PATH')" \
  ruby -Ilib fuzz/fuzz_lml_parse.rb -max_total_time=60
```

On macOS ruzzy needs Homebrew LLVM and a non-system Ruby, and the preload
variable is `DYLD_INSERT_LIBRARIES`; see the
[ruzzy macOS notes](https://github.com/trailofbits/ruzzy#notes-for-macos-users).

## In CI

`.github/workflows/fuzz.yml` runs ClusterFuzzLite nightly (`schedule`) and
on `workflow_dispatch` only — never on pull requests — so fuzzing cannot
block PR CI. It calls `google/clusterfuzzlite/actions/build_fuzzers` and
`run_fuzzers` (pinned by commit SHA) with `language: ruby`, `sanitizer:
address`, `fuzz-seconds: 60` and `mode: batch`.

The build runs `.clusterfuzzlite/build.sh`, which compiles the gem from
the checkout with Rust 1.100.0, copies ruzzy from the builder image's
`/install/ruzzy` into `$OUT/fuzz-gem`, and installs the harness and its
wrapper. Corpus and crash artifacts appear on the workflow run summary;
the action image's runner supplies Ruby 3.3.1, matching the builder.

To preview the setup outside GitHub Actions, the same build integration
runs through ClusterFuzzLite's helper from an OSS-Fuzz checkout:

```sh
python infra/helper.py build_image --external .
python infra/helper.py build_fuzzers --external --sanitizer address .
```
