# frozen_string_literal: true

# Asciidoctor numbering from a kaleidl profile
# (kaleidl/kaleidl-ruby#108). In the gem's lib: require it when
# Asciidoctor is present (`require "kaleidl/asciidoctor_numbering"`) —
# asciidoctor stays a development dependency, never a hard dependency of
# the gem.
#
# Two ways in:
#
#     # the registry, in code: number one document with a profile
#     registry = KaleidlAsciidoctor.registry("iso_iec_label_style.yaml")
#     Asciidoctor.convert(source, extension_registry: registry)
#
#     # the attribute, from the command line: register globally, then
#     # name the profile with `:kaleidl-profile:` in the document
#     KaleidlAsciidoctor.register!
#     #   asciidoctor -r kaleidl/asciidoctor_numbering \
#     #     -a kaleidl-profile=iso_iec_label_style.yaml document.adoc
#
# Maps an Asciidoctor document onto the MN 112 element vocabulary the
# testsuite vectors use — sections become clauses and subclauses,
# appendix sections annexes (and their sections annex clauses), a
# `[preface]` section unnumbered front matter (an Introduction's
# subclauses number 0.1, 0.2 through IntroductionContext), a
# `[bibliography]` section unnumbered back matter with numbered
# bibliography items, a titled
# image block a figure, a table a table, an example block an example, a
# NOTE admonition a note, ordered/unordered list items the profile's
# list-item types — labels the tree with the profile
# ({Kaleidl::Engine}) and writes the result back:
#
# * every labelled node carries `kaleidl-assignment` and
#   `kaleidl-reference` attributes (the two label forms);
# * section titles are prefixed with the assignment (`1 Scope`,
#   `1.1 General`, `Annex A Extra`) — run Asciidoctor with `:sectnums:`
#   off so its own section numbering stays out of the way;
# * block captions (`Table 1.`, `Example 1.`) are replaced with the
#   profile's assignment — Asciidoctor has no public caption setter, so
#   the adapter adds one (`attr_writer :caption`);
# * xrefs (`<<id>>`) render with the target's `reference` label through
#   the companion postprocessor — use `KaleidlAsciidoctor.registry`
#   to register both processors at once.
#
# Requires the `asciidoctor` gem (a development dependency here).

require "asciidoctor"
require "kaleidl"
require "strscan"

module KaleidlAsciidoctor
  # Asciidoctor computes a block's caption in the parser (its own
  # per-context counter, `Table 1. `) and exposes no setter; the adapter
  # replaces it with the profile's assignment after labelling.
  Asciidoctor::AbstractBlock.attr_writer :caption

  # The Treeprocessor: build the kaleidl tree, label it, write the labels
  # back onto the Asciidoctor nodes. Run it on a document once — the
  # section titles are prefixed in place.
  class Numbering < Asciidoctor::Extensions::Treeprocessor
    def initialize(profile_path)
      super()
      @profile = Kaleidl.load_profile(profile_path)
    end

    # element id -> the `reference` label, for the xref postprocessor.
    attr_reader :reference_labels

    def process(document)
      @pairs = []
      @ids = {}
      @seq = 0
      tree = document_element(document)
      labels = Kaleidl::Engine.new(@profile).label(tree).labels_by_element_id
      @reference_labels = {}
      @pairs.each do |node, id|
        label = labels[id]
        next unless label

        node.set_attr("kaleidl-assignment", label.value)
        node.set_attr("kaleidl-reference", label.reference)
        @reference_labels[id] = label.reference
        if node.context == :section
          title = node.title.to_s
          node.title = title.empty? ? label.value : "#{label.value} #{title}"
        elsif node.caption
          node.caption = "#{label.value}. "
        end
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

    def children_for(parent, annex:, depth:, preface: false)
      parent.blocks.filter_map do |block|
        element_for(block, annex: annex, depth: depth, preface: preface)
      end
    end

    def element_for(block, annex:, depth:, preface: false)
      if block.context == :section
        section_element(block, annex: annex, depth: depth, preface: preface)
      else
        block_element(block, annex: annex, depth: depth)
      end
    end

    def section_element(block, annex:, depth:, preface: false)
      case block.sectname
      when "appendix"
        annex_element(block)
      when "preface"
        preface_element(block)
      when "bibliography"
        bibliography_element(block)
      else
        clause_element(block, annex: annex, depth: depth, preface: preface)
      end
    end

    def annex_element(block)
      element = register(block, "annex", "AnnexContext")
      element["children"] = children_for(block, annex: true, depth: 0)
      element
    end

    # `[preface]` sections are front matter: the Foreword and other
    # preface sections carry no label, and an Introduction's subclauses
    # number 0.1, 0.2 through the profile's IntroductionContext
    # (ISO/IEC Directives 13.4). Counting a preface as a clause would
    # shift every clause after it.
    def preface_element(block)
      introduction = block.id.to_s == "introduction" ||
        block.title.to_s.strip.casecmp?("introduction")
      element = register(block, introduction ? "introduction" : "preface",
                         introduction ? "IntroductionContext" : nil)
      element["children"] = children_for(block, annex: false, depth: 0, preface: true)
      element
    end

    # `[bibliography]` is unnumbered back matter; its list entries are
    # bibliography items under the profile's BibliographyContext ([1], [2];
    # ISO/IEC Directives 21.4).
    def bibliography_element(block)
      element = register(block, "bibliography", "BibliographyContext")
      element["children"] = block.blocks.flat_map do |child|
        if %i[ulist olist].include?(child.context)
          child.items.map { |item| register(item, "bibliography_item", nil) }
        else
          [element_for(child, annex: false, depth: 0)].compact
        end
      end
      element
    end

    def clause_element(block, annex:, depth:, preface:)
      if annex
        type = depth.zero? ? "clause" : "subclause"
        context = depth.zero? ? "AnnexClauseContext" : nil
        element = register(block, type, context)
        element["children"] = children_for(block, annex: true, depth: depth + 1)
      elsif preface
        element = register(block, "subclause", nil)
        element["children"] = children_for(block, annex: false, depth: depth + 1, preface: true)
      else
        type = depth.zero? ? "clause" : "subclause"
        context = depth.zero? ? "ClauseContext" : "SubclauseContext"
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

  # A Postprocessor that rewrites the text of xref anchors (`<<id>>`)
  # whose target was labelled to the target's `reference` label —
  # `Clause 1`, `1.1`, `Annex A`. Targets outside the labels keep
  # Asciidoctor's text. Reads the labels after the Treeprocessor ran.
  class XrefLabels < Asciidoctor::Extensions::Postprocessor
    OPEN_XREF = '<a href="#'
    CLOSE_XREF = "</a>"
    # StringScanner only learned String patterns in Ruby 3.4; the gem
    # supports Ruby 3.1+, so scan with simple literal Regexps (linear:
    # fixed strings, no quantifiers).
    OPEN_XREF_RE = /<a href="#/
    QUOTE_RE = /"/
    CLOSE_XREF_RE = %r{</a>}

    def initialize(numbering)
      super()
      @numbering = numbering
    end

    # Rewrites every `<a href="#id">...</a>` anchor in one forward pass.
    # The former `gsub(%r{<a href="#([^"]+)">(.*?)</a>}m)` rescanned to the
    # end of the output for `</a>` from each unclosed `<a href="#...">` —
    # polynomial time on hostile HTML (CodeQL rb/polynomial-redos,
    # kaleidl/kaleidl-ruby#181). Here the string is scanned with a
    # monotonically advancing pointer; each byte is visited a bounded
    # number of times, so the postprocessor is linear in the output size.
    #
    # Behaviour is unchanged: a labelled target's link text becomes its
    # reference label (replacing any nested markup), an unlabelled target
    # keeps its inner text verbatim, and the first `</a>` after the opening
    # tag closes the link.
    def process(_document, output)
      labels = @numbering.reference_labels || {}
      scanner = StringScanner.new(output)
      out = String.new(encoding: output.encoding)
      emitted = 0
      while scanner.skip_until(OPEN_XREF_RE)
        start = scanner.pos - OPEN_XREF.bytesize
        quoted = scanner.scan_until(QUOTE_RE)
        unless quoted
          # No closing quote of the id anywhere after the prefix: no
          # anchor can open (the literal prefix itself is left intact).
          break
        end
        id = quoted.delete_suffix('"')
        quote_pos = scanner.pos - 1
        if scanner.peek(1) != ">"
          # The first quote after the prefix is not followed by `>`: the
          # candidate fails. Only starts whose own prefix overlaps this
          # quote (the 10-byte window ending at it) can still succeed, so
          # commit the text before that window and resume there.
          resume = [quote_pos - (OPEN_XREF.bytesize - 1), start + 1].max
          out << output.byteslice(emitted, resume - emitted)
          emitted = resume
          scanner.pos = resume
          next
        end
        scanner.pos += 1 # consume the `>`
        tag_end = scanner.pos
        if id.empty?
          # `<a href="#">` has no id ([^"]+); not an anchor to rewrite.
          out << output.byteslice(emitted, tag_end - emitted)
          emitted = tag_end
          next
        end
        inner = scanner.scan_until(CLOSE_XREF_RE)
        unless inner
          # No `</a>` remains anywhere after the opening tag; no later
          # candidate can close either, so leave the rest untouched.
          break
        end
        out << output.byteslice(emitted, start - emitted)
        out << OPEN_XREF << id << '">'
        out << (labels[id] || inner.delete_suffix(CLOSE_XREF))
        out << CLOSE_XREF
        emitted = scanner.pos
      end
      out << output.byteslice(emitted, output.bytesize - emitted)
      out
    end
  end

  # The full extension: the numbering Treeprocessor plus the xref
  # Postprocessor sharing its labels.
  def self.registry(profile_path)
    numbering = Numbering.new(profile_path)
    Asciidoctor::Extensions.create do
      treeprocessor numbering
      postprocessor XrefLabels.new(numbering)
    end
  end

  # A Treeprocessor that reads the profile from the document attribute
  # `kaleidl-profile` (a path, relative to the document's directory) and
  # numbers the document with it — the form that needs no code:
  #
  #   asciidoctor -r kaleidl/asciidoctor_numbering -a kaleidl-profile=iso_iec_label_style.yaml doc.adoc
  #
  # A document that names no profile is left to Asciidoctor's own
  # numbering, with a warning on stderr.
  class ProfileNumbering < Asciidoctor::Extensions::Treeprocessor
    def process(document)
      profile_path = document.attr("kaleidl-profile")
      if profile_path.nil? || profile_path.empty?
        Kaleidl::Diagnostics.warn(
          code: "KALEIDL_NO_PROFILE_ATTRIBUTE",
          message: "kaleidl: no `kaleidl-profile` document attribute; numbering left to Asciidoctor",
        )
        return document
      end
      path = File.expand_path(profile_path, document.base_dir)
      @numbering = Numbering.new(path)
      @numbering.process(document)
      document
    end

    # The xref postprocessor reads the labels after the walk.
    def reference_labels
      @numbering&.reference_labels
    end
  end

  # Registers the attribute-driven extension globally (for `asciidoctor -r
  # kaleidl/asciidoctor_numbering`); a document opts in through its
  # `kaleidl-profile` attribute.
  def self.register!
    numbering = ProfileNumbering.new
    Asciidoctor::Extensions.register(:kaleidl_profile) do
      treeprocessor numbering
      postprocessor XrefLabels.new(numbering)
    end
  end
end
