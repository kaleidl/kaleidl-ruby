# ClusterFuzzLite builder image for kaleidl-ruby (kaleidl/kaleidl-ruby#187).
#
# Built from the repository root (the .clusterfuzzlite build context).
# The OSS-Fuzz Ruby builder provides Ruby 3.3.1, clang/libFuzzer and
# ruzzy installed under /install/ruzzy; the Rust toolchain below builds
# the gem's magnus extension from source in build.sh.
#
# Both images are pinned by digest (kaleidl/kaleidl-ruby#193):
#   gcr.io/oss-fuzz-base/base-builder-ruby:ubuntu-24-04
#     @sha256:7244c03d88f62236b13629c9bd8b3962c85ac1a83c3065b3beb8609218f9f9e3
#   docker.io/library/rust:1.100.0 (multi-arch OCI index)
#     @sha256:e84068000361bf3d4a5ba2b7647f62893528b1eb9f847d7a23b493f5ce8ea254
#
# How to refresh the pins (when RUST_TOOLCHAIN or the tags move):
#   base-builder-ruby (GCR v2 API; use the docker-content-digest header):
#     token=$(curl -fsSL \
#       'https://gcr.io/v2/token?service=gcr.io&scope=repository:oss-fuzz-base/base-builder-ruby:pull' \
#       | jq -r .token)
#     curl -fsSI -H "Authorization: Bearer $token" \
#       -H 'Accept: application/vnd.docker.distribution.manifest.v2+json' \
#       https://gcr.io/v2/oss-fuzz-base/base-builder-ruby/manifests/ubuntu-24-04 \
#       | grep -i '^docker-content-digest:'
#   rust:<toolchain> (Docker Hub tag API returns the index digest in .digest;
#   or query registry-1.docker.io with Accept: application/vnd.oci.image.index.v1+json):
#     curl -fsSL \
#       https://hub.docker.com/v2/repositories/library/rust/tags/1.100.0 \
#       | jq -r .digest
FROM docker.io/library/rust:1.100.0@sha256:e84068000361bf3d4a5ba2b7647f62893528b1eb9f847d7a23b493f5ce8ea254 AS rust

FROM gcr.io/oss-fuzz-base/base-builder-ruby:ubuntu-24-04@sha256:7244c03d88f62236b13629c9bd8b3962c85ac1a83c3065b3beb8609218f9f9e3

# The gem's extension is a Rust cdylib compiled by `gem install` through
# rb-sys. Pin the same toolchain as CI and the release cross-gems
# (RUST_TOOLCHAIN in .github/workflows/release.yml). The toolchain is
# copied from the digest-pinned official Rust image instead of piping a
# downloaded rustup installer into sh; the Rust image installs rustup into
# /usr/local/rustup and cargo into /usr/local/cargo with these same paths.
ENV RUST_TOOLCHAIN=1.100.0
ENV RUSTUP_HOME=/usr/local/rustup
ENV CARGO_HOME=/usr/local/cargo
ENV PATH=/usr/local/cargo/bin:$PATH
COPY --from=rust /usr/local/rustup /usr/local/rustup
COPY --from=rust /usr/local/cargo /usr/local/cargo
RUN chmod -R a+w /usr/local/cargo /usr/local/rustup

# rb-sys runs bindgen to generate the Ruby bindings, and bindgen loads
# libclang at build time. The OSS-Fuzz base image builds LLVM but strips
# /usr/local/lib/libclang* to slim the image, so install the Ubuntu
# libclang shared library from the distribution packages.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libclang-dev \
    && apt-get autoremove -y \
    && rm -rf /var/lib/apt/lists/*

COPY . $SRC/kaleidl-ruby
WORKDIR $SRC/kaleidl-ruby
COPY .clusterfuzzlite/build.sh $SRC/
