# Vendored: the Ruby 4.1.0 musl cross-build fix

`0001-Fix-build-on-musl-unlink-statx-types.patch` is rake-compiler-dock's
cross-build patch for Ruby 4.1.0 final (MIT, rake-compiler/rake-compiler-dock,
`build/patches2/ruby-4.1.0/`), fetched from PR rake-compiler-dock#226 at
`2c1b83b9820b` (2026-12-26). It carries the upstream fix for ruby/ruby#21211:
Ruby 4.1.0 does not compile on musl because `file.c` uses `__u32`/`__u64`
without including `<linux/types.h>`; the patch switches them to the standard
`uint32_t`/`uint64_t`. Applied to the 4.1.0 tarball by
`../Dockerfile.ruby-4.1.0` before `rake-compiler cross-ruby VERSION=4.1.0`.

The other two 4.1.0 cross-build patches rake-compiler-dock ships are the
ones the rake-compiler-dock 1.13.0.rc2 base image already carries under
`build/patches2/ruby-4.1.0-preview2/` (byte-identical for 4.1.0), so the
Dockerfile reuses them from the image.

Drop this directory with the Dockerfile once the stable rake-compiler-dock
1.13.0 image ships (rake-compiler-dock#222).
