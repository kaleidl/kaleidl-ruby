# frozen_string_literal: true

# Downstream integration example: a Metanorma-style standard numbered by
# the Asciidoctor adapter (kaleidl/kaleidl-ruby#151).
#
#   ruby -Ilib examples/metanorma_style/metanorma_style.rb

require "kaleidl/asciidoctor_numbering"

DIR = __dir__
PROFILE = File.join(DIR, "profile.yaml")
DOCUMENT = File.join(DIR, "document.adoc")

def print_labels(document)
  puts "== Labels (assignment | reference)"
  printf "%-11s %-32s %-12s %s\n", "kind", "id", "assignment", "reference"
  KaleidlAsciidoctor.rows(document).each do |kind, id, assignment, reference|
    printf "%-11s %-32s %-12s %s\n", kind, id, assignment, reference
  end
end

def print_titles(document)
  puts
  puts "== Section titles after numbering"
  document.find_by(context: :section)
    .select { |section| section.level.positive? }
    .each { |section| puts "  #{section.title}" }
end

def print_xrefs(document)
  paragraph = document.find_by { |block| block.id == "xrefs" }.first
  html = Asciidoctor.convert(File.read(DOCUMENT), safe: :safe,
                             extension_registry: KaleidlAsciidoctor.registry(PROFILE))
  rendered = html[%r{<div id="xrefs" class="paragraph">\s*<p>(.*?)</p>}m, 1]

  puts
  puts "== Cross-references (source -> rendered reference labels)"
  puts "source:   #{paragraph.source.gsub(/\s+/, " ")}"
  puts "rendered: #{rendered.gsub(/\s+/, " ")}"
end

if $PROGRAM_NAME == __FILE__
  document = Asciidoctor.load_file(DOCUMENT, safe: :safe)
  KaleidlAsciidoctor::Numbering.new(PROFILE).process(document)

  style = Kaleidl.load_profile(PROFILE).style
  puts "Document: #{File.basename(DOCUMENT)}"
  puts "Profile:  #{File.basename(PROFILE)} (#{style.properties['name']})"
  puts
  print_labels(document)
  print_titles(document)
  print_xrefs(document)
end
