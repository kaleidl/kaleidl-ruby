# frozen_string_literal: true

require "rb_sys/extensiontask"
require "bundler/gem_tasks"

GEMSPEC = Gem::Specification.load("kaleidl.gemspec")

# The rb-sys compile task: cargo-builds ext/kaleidl into the cdylib and
# installs it as lib/kaleidl/kaleidl_ruby.<so|bundle> (what lib/kaleidl.rb
# requires to reach Kaleidl::Native). The task name is the extension
# crate's name (kaleidl_ruby) — rb-sys locates it through the workspace
# metadata; the lib_dir is the gem's require path.
RbSys::ExtensionTask.new("kaleidl_ruby", GEMSPEC) do |ext|
  ext.lib_dir = "lib/kaleidl"
end

begin
  require "rspec/core/rake_task"
  RSpec::Core::RakeTask.new(:spec)

  task default: %i[compile spec]
rescue LoadError
  task default: :compile
end
