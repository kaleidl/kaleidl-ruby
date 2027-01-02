# ClusterFuzzLite builder image for kaleidl-ruby (kaleidl/kaleidl-ruby#187).
#
# Built from the repository root (the .clusterfuzzlite build context).
# The OSS-Fuzz Ruby builder provides Ruby 3.3.1, clang/libFuzzer and
# ruzzy installed under /install/ruzzy; the Rust toolchain below builds
# the gem's magnus extension from source in build.sh.
FROM gcr.io/oss-fuzz-base/base-builder-ruby:ubuntu-24-04

# The gem's extension is a Rust cdylib compiled by `gem install` through
# rb-sys. Pin the same toolchain as CI and the release cross-gems
# (RUST_TOOLCHAIN in .github/workflows/release.yml).
ENV RUST_TOOLCHAIN=1.100.0
ENV RUSTUP_HOME=/usr/local/rustup
ENV CARGO_HOME=/usr/local/cargo
ENV PATH=/usr/local/cargo/bin:$PATH
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --profile minimal --default-toolchain "$RUST_TOOLCHAIN" \
    && chmod -R a+w /usr/local/cargo /usr/local/rustup

COPY . $SRC/kaleidl-ruby
WORKDIR $SRC/kaleidl-ruby
COPY .clusterfuzzlite/build.sh $SRC/
