# frozen_string_literal: true

require "rb_sys/extensiontask"
require "bundler/gem_tasks"
require "rubygems/package_task"

GEMSPEC = Gem::Specification.load("kaleidl.gemspec")

# The rb-sys compile task: cargo-builds ext/kaleidl into the cdylib and
# installs it as lib/kaleidl/kaleidl_ruby.<so|bundle> (what lib/kaleidl.rb
# requires to reach Kaleidl::Native). The task name is the extension
# crate's name (kaleidl_ruby) — rb-sys locates it through the workspace
# metadata; the lib_dir is the gem's require path.
RbSys::ExtensionTask.new("kaleidl_ruby", GEMSPEC) do |ext|
  ext.lib_dir = "lib/kaleidl"
end

# ===== Native Gem Building =====
# The platform-gem cross builds run through rb-sys-dock (the
# oxidize-rb/actions/cross-gem action in .github/workflows/release.yml):
# inside the dock container RUBY_TARGET is set, which flips the rb-sys
# ExtensionTask into cross mode and defines the native:kaleidl:<platform>
# packaging tasks. rake-compiler stages the prebuilt kaleidl_ruby cdylib
# into lib/kaleidl/, clears spec.extensions (no compile on install) and
# rb-sys strips the rb_sys dependency and the Rust sources from each
# platform gem. Locally, `rake build` / `rake gem:native:any` keep
# building the plain ruby-platform SOURCE gem (compile on install).
namespace :gem do
  desc "Build source gem (compile on install)"
  task "native:any" do
    sh "rake gem:platform:any gem"
  end

  desc "Define the gem task to build on any platform (compile on install)"
  task "platform:any" do
    spec = Gem::Specification.load("kaleidl.gemspec").dup
    task = Gem::PackageTask.new(spec)
    task.define
  end
end

begin
  require "rspec/core/rake_task"
  RSpec::Core::RakeTask.new(:spec)

  task default: %i[compile spec]
rescue LoadError
  task default: :compile
end
