# frozen_string_literal: true

# The Asciidoctor numbering adapter now lives in the gem
# (lib/kaleidl/asciidoctor_numbering.rb, kaleidl/kaleidl-ruby#108); this
# file keeps the standalone command line:
#
#   ruby -Ilib examples/asciidoctor_numbering.rb PROFILE.yaml DOCUMENT.adoc

require_relative "../lib/kaleidl/asciidoctor_numbering"

if $PROGRAM_NAME == __FILE__
  abort "usage: #{$PROGRAM_NAME} PROFILE.yaml DOCUMENT.adoc" unless ARGV.size == 2
  profile_path, adoc_path = ARGV
  document = Asciidoctor.load_file(adoc_path, safe: :safe)
  KaleidlAsciidoctor::Numbering.new(profile_path).process(document)
  KaleidlAsciidoctor.rows(document).each do |kind, id, assignment, reference|
    printf "%-10s %-16s %-12s %s\n", kind, id, assignment, reference
  end
end
