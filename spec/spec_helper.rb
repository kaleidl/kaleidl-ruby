# frozen_string_literal: true

require "json"
require "kaleidl"

# The vendored testsuite vectors (kaleidl/kaleidl-testsuite v0.1.1,
# byte-exact — CI diffs this directory against the tagged clone).
VECTORS = File.expand_path("../vectors", __dir__)

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
end
