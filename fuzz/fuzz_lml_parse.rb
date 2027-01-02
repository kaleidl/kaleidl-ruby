# frozen_string_literal: true

# ruzzy/libFuzzer target for the LML parser (kaleidl/kaleidl-ruby#187).
#
# Feeds arbitrary bytes to Kaleidl.load_lml, the MN 112 LML front end of
# the kaleidl-rs core behind the magnus extension. Malformed input is
# expected to raise Kaleidl::ParseError, a syntactically valid profile
# with an unresolved reference raises Kaleidl::ResolutionError, and bytes
# that are not valid UTF-8 raise EncodingError from the Ruby ⇄ Rust
# string conversion; only those rejections are rescued. Anything else —
# a Rust panic, a segfault, an unexpected Ruby exception — propagates
# to libFuzzer as a crash.
#
# Local run (see fuzz/README.md):
#   gem install kaleidl ruzzy
#   LD_PRELOAD=$(ruby -e 'require "ruzzy"; print Ruzzy::ASAN_PATH') \
#     ruby fuzz/fuzz_lml_parse.rb -max_total_time=60

require "kaleidl"
require "ruzzy"

test_one_input = lambda do |data|
  source = data.dup.force_encoding(Encoding::UTF_8)
  begin
    Kaleidl.load_lml(source)
  rescue Kaleidl::ParseError, Kaleidl::ResolutionError, EncodingError
    # Expected rejection of arbitrary input, not a fuzz target failure.
  end
  0
end

Ruzzy.fuzz(test_one_input)
