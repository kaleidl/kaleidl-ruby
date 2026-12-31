# frozen_string_literal: true

require_relative "lib/kaleidl/version"

Gem::Specification.new do |spec|
  spec.name = "kaleidl"
  spec.version = Kaleidl::VERSION
  spec.platform = Gem::Platform::RUBY

  spec.authors = ["Ribose Inc."]
  spec.email = ["open.source@ribose.com"]

  spec.summary = "MN 112 (LADL) declarative document labeling and numbering engine for Ruby, " \
                 "deterministic across Ruby, Python, Rust and TypeScript."
  spec.description = "The kaleidl Ruby runtime: the MN 112 (LADL) declarative document " \
                     "labeling and numbering engine — clauses, annexes, figures, tables, notes " \
                     "and cross-references, with deterministic labels and provenance — compiled " \
                     "as a magnus/rb-sys Rust extension over the kaleidl-rs core and producing " \
                     "the same results as the Python, Rust and TypeScript runtimes."
  spec.homepage = "https://www.kaleidl.org"
  spec.license = "MIT"

  spec.metadata = {
    "bug_tracker_uri" => "https://github.com/kaleidl/kaleidl-ruby/issues",
    "changelog_uri" => "https://github.com/kaleidl/kaleidl-ruby/blob/main/CHANGELOG.md",
    "documentation_uri" => "https://www.kaleidl.org/guide",
    "homepage_uri" => "https://www.kaleidl.org",
    "source_code_uri" => "https://github.com/kaleidl/kaleidl-ruby",
    "rubygems_mfa_required" => "true",
  }

  # The extension crate and its sources travel with the gem so
  # `gem install kaleidl` compiles it via the rb-sys compile task.
  spec.extensions = ["ext/kaleidl/extconf.rb"]

  spec.files = Dir.glob("{lib,exe,ext,.cargo}/**/*") + %w[
    CHANGELOG.md
    Cargo.toml
    Cargo.lock
    LICENSE
    README.md
    Rakefile
    kaleidl.gemspec
  ]
  spec.files.reject! { |f| File.directory?(f) }
  # Cargo build trees are never gem content.
  spec.files.reject! { |f| f.include?("/target/") || f.start_with?("target/") }
  # Locally compiled artifacts (the rb-sys compile task output) are not
  # source and never ship in the gem.
  spec.files.reject! { |f| f =~ /\.(so|bundle|dylib|dll)\Z/ }
  spec.require_paths = ["lib"]

  # The `kaleidl` command line (kaleidl/kaleidl-ruby#107).
  spec.bindir = "exe"
  spec.executables = ["kaleidl"]

  spec.required_ruby_version = ">= 3.1"

  # Required at install time: extconf.rb builds the Rust extension
  # through rb-sys' mkmf shim.
  spec.add_dependency "precono", "~> 0.1"
  spec.add_dependency "rb_sys", "~> 0.9.130"
end
