# frozen_string_literal: true

require "optparse"
require "json"

module Kaleidl
  # The `kaleidl` command line: label a document tree, print a profile's
  # canonical LML, validate profiles, print the versions.
  module CLI
    USAGE = <<~USAGE
      usage: kaleidl <command> [options] [args]

      commands:
        label [--catalog FILE] [--format json|text|manifest] [--compiled] PROFILE DOCUMENT
            label the document tree with the profile; prints the labels
            keyed by element id (assignment and reference); manifest adds
            each label's provenance: hierarchical path, sequence_value,
            position and labeller_id; --compiled reads a compiled profile
        compile PROFILE [OUT]
            compile the profile to the cache form (JSON) — loads without
            the grammar; printed to stdout, or written to OUT
        to-lml PROFILE
            print the canonical LML realization of a profile
        validate PROFILE...
            load each profile; the first failure exits 1
        version
            the gem version and the engine (core) version

      A profile path ending in .yaml or .yml parses as YAML, anything else
      as LML. A document is JSON in the testsuite vectors' shape: a "root"
      element (or the bare element) carrying id, type, context,
      definition, number and children.
    USAGE

    # A CLI-level error carrying its exit status.
    class Failure < StandardError
      attr_reader :status

      def initialize(message, status = 1)
        super(message)
        @status = status
      end
    end

    module_function

    # Runs the command line and returns the process exit status.
    def run(argv)
      command, *rest = argv
      case command
      when "label" then label(rest)
      when "compile" then compile(rest)
      when "to-lml" then to_lml(rest)
      when "validate" then validate(rest)
      when "version", "--version", "-v" then version
      when "help", "--help", "-h" then $stdout.puts(USAGE) || 0
      when nil then raise Failure.new("no command given (see `kaleidl help`)", 2)
      else raise Failure.new("unknown command #{command.inspect} (see `kaleidl help`)", 2)
      end
    rescue Failure => e
      warn "kaleidl: #{e.message}"
      e.status
    rescue Kaleidl::Error, OptionParser::ParseError, JSON::ParserError, Errno::ENOENT => e
      warn "kaleidl: #{e.message}"
      1
    end

    def label(argv)
      catalog_path = nil
      format = "json"
      compiled = false
      OptionParser.new do |opts|
        opts.banner = "usage: kaleidl label [--catalog FILE] [--format json|text|manifest] [--compiled] PROFILE DOCUMENT"
        opts.on("--catalog FILE", "host label catalog: JSON message id -> Fluent pattern") { |v| catalog_path = v }
        opts.on("--format FORMAT", %w[json text manifest], "json (default), text or manifest") { |v| format = v }
        opts.on("--compiled", "PROFILE is a compiled profile (kaleidl compile), not LML or YAML") { compiled = true }
      end.parse!(argv)
      profile_path, document_path = argv
      unless profile_path && document_path
        raise Failure.new("usage: kaleidl label [--catalog FILE] [--format json|text|manifest] [--compiled] PROFILE DOCUMENT", 2)
      end

      profile = load_profile_arg(profile_path, compiled: compiled)
      document = JSON.parse(File.read(document_path))
      root = document.is_a?(Hash) && document.key?("root") ? document["root"] : document
      catalog = catalog_path ? JSON.parse(File.read(catalog_path)) : {}
      labels = Kaleidl::Engine.new(profile, catalog).label(build_element(root)).labels_by_element_id

      case format
      when "text"
        labels.each { |id, label| $stdout.puts "#{id}\t#{label.value}\t#{label.reference}" }
      when "manifest"
        out = {}
        walk_ids(root) do |id|
          out[id] = manifest_entry(labels[id]) if labels.key?(id)
        end
        $stdout.puts JSON.generate(out)
      else
        out = labels.to_h do |id, label|
          [id, { "assignment" => label.value, "reference" => label.reference }]
        end
        $stdout.puts JSON.generate(out)
      end
      0
    end

    # The full provenance record of one label, the same shape the core's
    # `manifest` bin prints (kaleidl/kaleidl-rs#85).
    def manifest_entry(label)
      {
        "assignment" => label.value, "reference" => label.reference,
        "hierarchical" => label.hierarchical, "sequence_value" => label.sequence_value,
        "position" => label.position, "labeller_id" => label.labeller_id
      }
    end

    # The profile behind a path: the compiled form with --compiled, the
    # YAML or LML realization otherwise.
    def load_profile_arg(path, compiled: false)
      compiled ? Kaleidl.load_profile_compiled(File.read(path)) : Kaleidl.load_profile(path)
    end

    def compile(argv)
      profile_path, out_path = argv
      raise Failure.new("usage: kaleidl compile PROFILE [OUT]", 2) unless profile_path

      text = Kaleidl.load_profile(profile_path).to_compiled
      if out_path
        File.write(out_path, text)
        $stdout.puts "#{out_path}\t#{text.bytesize} bytes\t#{Kaleidl::COMPILED_PROFILE_SCHEMA}"
      else
        $stdout.print(text.end_with?("\n") ? text : "#{text}\n")
      end
      0
    end

    # Yields the non-empty element ids of a document tree in document
    # order (the manifest's key order, as in the core's manifest bin).
    def walk_ids(node, &block)
      unless node.is_a?(Hash)
        return
      end

      yield node["id"] if node["id"].is_a?(String) && !node["id"].empty?
      (node["children"] || []).each { |child| walk_ids(child, &block) }
    end

    def build_element(node)
      unless node.is_a?(Hash) && node["type"]
        raise Failure.new("a document element is a JSON object with a type")
      end

      element = Kaleidl::ContentElement.new(
        id: node["id"], type: node["type"], context: node["context"],
        definition: node["definition"], number: node["number"]
      )
      (node["children"] || []).each { |child| element.add_child(build_element(child)) }
      element
    end

    def to_lml(argv)
      profile_path = argv.first
      raise Failure.new("usage: kaleidl to-lml PROFILE", 2) unless profile_path

      lml = Kaleidl.load_profile(profile_path).to_lml
      $stdout.print(lml.end_with?("\n") ? lml : "#{lml}\n")
      0
    end

    def validate(argv)
      raise Failure.new("usage: kaleidl validate PROFILE...", 2) if argv.empty?

      status = 0
      argv.each do |path|
        profile = Kaleidl.load_profile(path)
        $stdout.puts "ok\t#{path}\t#{profile.instances.size} instances"
      rescue Kaleidl::Error => e
        warn "kaleidl: #{path}: #{e.message}"
        status = 1
      end
      status
    end

    def version
      $stdout.puts "kaleidl #{Kaleidl::VERSION} (engine #{Kaleidl.version})"
      0
    end
  end
end
