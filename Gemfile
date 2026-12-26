# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# Development dependencies live here, not in the gemspec: consumers of the
# published gem should never resolve or install dev-only gems.
gem "rake", "~> 13.0"
gem "rake-compiler", "~> 1.2"
gem "rspec", "~> 3.0"

# The Asciidoctor numbering adapter (examples/asciidoctor_numbering.rb,
# kaleidl/kaleidl-ruby#108): dev-only, never a runtime dependency.
gem "asciidoctor", "~> 2.0"
# asciidoctor requires logger, a bundled (not default) gem on Ruby 4.0+.
gem "logger"
