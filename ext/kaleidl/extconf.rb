require "mkmf"
require "rb_sys/mkmf"

# dir ext/kaleidl, target kaleidl_ruby — the artifact base name must
# match the crate name (rb-sys looks for the cdylib libkaleidl_ruby).
create_rust_makefile("kaleidl/kaleidl_ruby")
