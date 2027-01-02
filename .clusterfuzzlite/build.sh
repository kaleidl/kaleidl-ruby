#!/bin/bash -eu
# ClusterFuzzLite build for the kaleidl gem and the ruzzy LML parser
# fuzz target (kaleidl/kaleidl-ruby#187).
#
# Runs inside the image from .clusterfuzzlite/Dockerfile: builds the gem
# from $SRC/kaleidl-ruby (compiling the magnus extension), installs it
# and ruzzy into $OUT/fuzz-gem so the runner image needs no external gem
# path, copies fuzz/fuzz_lml_parse.rb to $OUT, and writes the executable
# libFuzzer wrapper $OUT/fuzz_lml_parse.

# The base builder exports C/C++/Rust sanitizer and coverage flags for
# native fuzz targets. This project fuzzes through ruzzy, whose ASAN
# runtime is preloaded at run time, and the gem's Rust extension is
# built as a normal release cdylib: stable Rust rejects -Zsanitizer and
# the base Ruby is not ASAN-built, so clear the flags.
unset CFLAGS CXXFLAGS RUSTFLAGS

GEM_DIR="$OUT/fuzz-gem"
mkdir -p "$GEM_DIR"
export GEM_HOME="$GEM_DIR"
export GEM_PATH="$GEM_DIR:/install/ruzzy"

# Build the gem from the checkout and install it into the gem home that
# travels with the fuzz target. `gem install` compiles the magnus
# extension through rb-sys and cargo.
cd "$SRC/kaleidl-ruby"
gem build kaleidl.gemspec
gem install --no-document --verbose kaleidl-*.gem

# ruzzy is preinstalled in the base-builder-ruby image at /install/ruzzy;
# copy it into the same gem home so the runner image can require it. Its
# native extension matches the base image's Ruby 3.3.1.
cp -a /install/ruzzy/. "$GEM_DIR/"

cp "$SRC/kaleidl-ruby/fuzz/fuzz_lml_parse.rb" "$OUT/fuzz_lml_parse.rb"

# targets_list recognises a fuzz target by an executable root file of
# $OUT that mentions LLVMFuzzerTestOneInput; this wrapper sets up ruzzy's
# preloaded ASAN + libFuzzer runtime and the gem path, then runs the
# harness. RUZZY_ARGV0 makes libFuzzer re-execute the wrapper itself
# (for -fork, -merge and crash reproduction).
cat > "$OUT/fuzz_lml_parse" <<'WRAPPER'
#!/usr/bin/env bash
# LLVMFuzzerTestOneInput for fuzzer detection.
this_dir=$(dirname "$0")
export GEM_HOME="$this_dir/fuzz-gem"
export GEM_PATH="$this_dir/fuzz-gem"
export RUZZY_ARGV0="$this_dir/fuzz_lml_parse"
ASAN_OPTIONS="allocator_may_return_null=1:detect_leaks=0:use_sigaltstack=0" \
LD_PRELOAD="$(ruby -e 'require "ruzzy"; print Ruzzy::ASAN_PATH')" \
  exec ruby "$this_dir/fuzz_lml_parse.rb" "$@"
WRAPPER
chmod +x "$OUT/fuzz_lml_parse"
