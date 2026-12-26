# frozen_string_literal: true

# Asciidoctor numbering from a kaleidl profile
# (kaleidl/kaleidl-ruby#108).
#
#   ruby -Ilib examples/asciidoctor_numbering.rb PROFILE.yaml DOCUMENT.adoc
#
# Maps an Asciidoctor document onto the MN 112 element vocabulary the
# testsuite vectors use — sections become clauses and subclauses,
# appendix sections annexes (and their sections annex clauses), a titled
# image block a figure, a table a table, an example block an example, a
# NOTE admonition a note, ordered/unordered list items the profile's
# list-item types — labels the tree with the profile
# ({Kaleidl::Engine}) and writes the result back:
#
# * every labelled node carries `kaleidl-assignment` and
#   `kaleidl-reference` attributes (the two label forms);
# * section titles are prefixed with the assignment (`1 Scope`,
#   `1.1 General`, `Annex A Extra`) — run Asciidoctor with `:sectnums:`
#   off so its own section numbering stays out of the way.
#
# Block captions (`Table 1.`, `Example 1.`) are produced by
# Asciidoctor's own per-context counters; replacing them needs a
# converter-level override and is left to the integration that adopts
# this prototype.
#
# Requires the `asciidoctor` gem (a development dependency here).

require "asciidoctor"
require "kaleidl"

module KaleidlAsciidoctor
  # The Treeprocessor: build the kaleidl tree, label it, write the labels
  # back onto the Asciidoctor nodes. Run it on a document once — the
  # section titles are prefixed in place.
  class Numbering < Asciidoctor::Extensions::Treeprocessor
    def initialize(profile_path)
      super()
      @profile = Kaleidl.load_profile(profile_path)
    end

    def process(document)
      @pairs = []
      @ids = {}
      @seq = 0
      tree = document_element(document)
      labels = Kaleidl::Engine.new(@profile).label(tree).labels_by_element_id
      @pairs.each do |node, id|
        label = labels[id]
        next unless label

        node.set_attr("kaleidl-assignment", label.value)
        node.set_attr("kaleidl-reference", label.reference)
        next unless node.context == :section

        title = node.title.to_s
        node.title = title.empty? ? label.value : "#{label.value} #{title}"
      end
      document
    end

    private

    def document_element(document)
      {
        "type" => "document", "id" => "doc", "context" => "DocumentContext",
        "children" => children_for(document, annex: false, depth: 0)
      }
    end

    def children_for(parent, annex:, depth:)
      parent.blocks.filter_map { |block| element_for(block, annex: annex, depth: depth) }
    end

    def element_for(block, annex:, depth:)
      if block.context == :section
        section_element(block, annex: annex, depth: depth)
      else
        block_element(block, annex: annex, depth: depth)
      end
    end

    def section_element(block, annex:, depth:)
      if block.sectname == "appendix"
        element = register(block, "annex", "AnnexContext")
        element["children"] = children_for(block, annex: true, depth: 0)
      elsif annex
        type = depth.zero? ? "clause" : "subclause"
        context = depth.zero? ? "AnnexClauseContext" : nil
        element = register(block, type, context)
        element["children"] = children_for(block, annex: true, depth: depth + 1)
      else
        type = depth.zero? ? "clause" : "subclause"
        context = depth.zero? ? "ClauseContext" : nil
        element = register(block, type, context)
        element["children"] = children_for(block, annex: false, depth: depth + 1)
      end
      element
    end

    def block_element(block, annex:, depth:)
      case block.context
      when :image then register(block, "figure", nil)
      when :table then register(block, "table", nil)
      when :example
        element = register(block, "example", nil)
        element["children"] = children_for(block, annex: annex, depth: depth)
        element
      when :admonition then block.style == "NOTE" ? register(block, "note", nil) : nil
      when :olist then list_element(block, ordered: true)
      when :ulist then list_element(block, ordered: false)
      end
    end

    def list_element(block, ordered:)
      element = register(block, "list", "ListContext")
      item_type = ordered ? "list_item_ordered_level1" : "list_item_unordered"
      element["children"] = block.items.map { |item| register(item, item_type, nil) }
      element
    end

    # Registers the Asciidoctor node under an element id (its own when
    # unique, a synthetic one otherwise) and returns the element hash.
    def register(node, type, context)
      id = node.id.to_s
      if id.empty? || @ids.key?(id)
        @seq += 1
        id = "kaleidl-#{@seq}"
      end
      @ids[id] = node
      @pairs << [node, id]
      element = { "type" => type, "id" => id }
      element["context"] = context if context
      element
    end
  end

  # The labelled nodes of a document as [kind, id, assignment,
  # reference] rows, in document order.
  def self.rows(document)
    document.find_by { |node| node.attr?("kaleidl-assignment") }.map do |node|
      [node.context, node.id, node.attr("kaleidl-assignment"), node.attr("kaleidl-reference")]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: #{$PROGRAM_NAME} PROFILE.yaml DOCUMENT.adoc" unless ARGV.size == 2
  profile_path, adoc_path = ARGV
  document = Asciidoctor.load_file(adoc_path, safe: :safe)
  KaleidlAsciidoctor::Numbering.new(profile_path).process(document)
  KaleidlAsciidoctor.rows(document).each do |kind, id, assignment, reference|
    printf "%-10s %-16s %-12s %s\n", kind, id, assignment, reference
  end
end
