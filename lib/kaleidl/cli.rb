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
        verify [--labels FILE] [--catalog FILE] [--format text|json] [--compiled] PROFILE DOCUMENT
            re-label the document and check the labels the document
            carries — each element's "label" (or "kaleidl-assignment" /
            "kaleidl-reference") field, or a {id: label} map given with
            --labels — against the profile; every element whose label
            differs is reported with its expected label and provenance,
            and the command exits 1 on any drift
        compile PROFILE [OUT]
            compile the profile to the cache form (JSON) — loads without
            the grammar; printed to stdout, or written to OUT
        to-lml PROFILE
            print the canonical LML realization of a profile
        validate PROFILE...
            load each profile; the first failure exits 1
        lint [--format text|json] [--sarif] PROFILE...
            the profile lint: instances no path from the style reaches,
            contexts no labeller labels in, labellers without a template,
            duplicate labeller ids, sequences shadowing a built-in; one
            finding per line (path, severity, code, instance, message)
            with --format text, a {path: [findings]} JSON object with
            --format json, or SARIF 2.1.0 JSON with --sarif (Precono.to_sarif);
            exits 1 on any "error" finding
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
      when "verify" then verify(rest)
      when "compile" then compile(rest)
      when "to-lml" then to_lml(rest)
      when "validate" then validate(rest)
      when "lint" then lint(rest)
      when "version", "--version", "-v" then version
      when "help", "--help", "-h" then $stdout.puts(USAGE) || 0
      when nil then raise Failure.new("no command given (see `kaleidl help`)", 2)
      else raise Failure.new("unknown command #{command.inspect} (see `kaleidl help`)", 2)
      end
    rescue Failure => e
      Kaleidl::Diagnostics.emit(
        code: "KALEIDL_CLI_ERROR", severity: "error",
        message: "kaleidl: #{e.message}",
      )
      e.status
    rescue Kaleidl::Error, OptionParser::ParseError, JSON::ParserError, Errno::ENOENT => e
      Kaleidl::Diagnostics.emit(
        code: "KALEIDL_CLI_ERROR", severity: "error",
        message: "kaleidl: #{e.message}",
      )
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

    # `kaleidl verify`: re-label the document tree and compare the labels
    # the document carries — inline element fields or a {id: label} map —
    # with what the profile produces; every differing element is reported.
    def verify(argv)
      catalog_path = nil
      labels_path = nil
      format = "text"
      compiled = false
      OptionParser.new do |opts|
        opts.banner = "usage: kaleidl verify [--labels FILE] [--catalog FILE] [--format text|json] [--compiled] PROFILE DOCUMENT"
        opts.on("--labels FILE", "labels map JSON: element id -> label string or {assignment, reference}") { |v| labels_path = v }
        opts.on("--catalog FILE", "host label catalog: JSON message id -> Fluent pattern") { |v| catalog_path = v }
        opts.on("--format FORMAT", %w[text json], "text (default) or json") { |v| format = v }
        opts.on("--compiled", "PROFILE is a compiled profile (kaleidl compile), not LML or YAML") { compiled = true }
      end.parse!(argv)
      profile_path, document_path = argv
      unless profile_path && document_path
        raise Failure.new("usage: kaleidl verify [--labels FILE] [--catalog FILE] [--format text|json] [--compiled] PROFILE DOCUMENT", 2)
      end

      profile = load_profile_arg(profile_path, compiled: compiled)
      document = JSON.parse(File.read(document_path))
      root = document.is_a?(Hash) && document.key?("root") ? document["root"] : document
      catalog = catalog_path ? JSON.parse(File.read(catalog_path)) : {}
      expected = Kaleidl::Engine.new(profile, catalog).label(build_element(root)).labels_by_element_id
      found = labels_path ? found_from_map(JSON.parse(File.read(labels_path))) : found_in_tree(root)
      if found.empty?
        raise Failure.new("no labels found in #{document_path} (put label fields on the elements or pass --labels FILE)")
      end

      drift = verify_drift(root, found, expected)
      if format == "json"
        $stdout.puts JSON.generate({ "ok" => drift.empty?, "checked" => found.size, "drift" => drift })
      elsif drift.empty?
        $stdout.puts "ok\t#{found.size} labels"
      else
        drift.each { |entry| $stdout.puts verify_line(entry) }
        $stdout.puts "drift\t#{drift.size} of #{found.size} labels"
      end
      drift.empty? ? 0 : 1
    end

    # The labels a tree carries on its elements: any element's "label"
    # (a string, or an {assignment, reference} object) or its
    # "kaleidl-assignment" / "kaleidl-reference" fields, keyed by id.
    def found_in_tree(node, found = {})
      return found unless node.is_a?(Hash)

      id = node["id"]
      record = found_record(node["label"])
      if record.nil? && (node.key?("kaleidl-assignment") || node.key?("kaleidl-reference"))
        record = found_record("assignment" => node["kaleidl-assignment"], "reference" => node["kaleidl-reference"])
      end
      found[id] = record if record && id.is_a?(String) && !id.empty?
      (node["children"] || []).each { |child| found_in_tree(child, found) }
      found
    end

    # A {id => label} map from --labels, each label a string or an
    # {assignment, reference} object.
    def found_from_map(map)
      map.to_h { |id, value| [id, found_record(value) || {}] }
    end

    # One carried label normalized to {"assignment" =>, "reference" =>}.
    def found_record(value)
      case value
      when String
        { "assignment" => value }
      when Hash
        record = {}
        record["assignment"] = value["assignment"] if value.key?("assignment")
        record["reference"] = value["reference"] if value.key?("reference")
        record.empty? ? nil : record
      end
    end

    # Every element whose carried label differs from what the profile
    # produces: changed (assignment or carried reference differs), missing
    # (the profile labels the element, the document carries no label) or
    # unexpected (the document carries a label the profile does not give).
    def verify_drift(root, found, expected)
      drift = []
      seen = {}
      walk_ids(root) do |id|
        next if seen[id]

        seen[id] = true
        compare_label(id, found[id], expected[id], found.key?(id), drift)
      end
      found.each_key do |id|
        drift << verify_entry("unexpected", id, found[id], nil) unless seen[id]
      end
      drift
    end

    def compare_label(id, found_label, expected_label, carried, drift)
      if expected_label.nil?
        drift << verify_entry("unexpected", id, found_label, nil) if carried
      elsif !carried
        drift << verify_entry("missing", id, nil, expected_label)
      elsif found_label["assignment"] != expected_label.value ||
            (found_label.key?("reference") && found_label["reference"] != expected_label.reference)
        drift << verify_entry("changed", id, found_label, expected_label)
      end
    end

    def verify_entry(kind, id, found_label, expected_label)
      entry = { "id" => id, "kind" => kind, "found" => found_label }
      if expected_label
        entry["expected"] = { "assignment" => expected_label.value, "reference" => expected_label.reference }
        entry["provenance"] = manifest_entry(expected_label).slice(
          "hierarchical", "sequence_value", "position", "labeller_id"
        )
      else
        entry["expected"] = nil
        entry["provenance"] = nil
      end
      entry
    end

    def verify_line(entry)
      provenance = entry["provenance"] || {}
      found = entry["found"] || {}
      expected_label = entry["expected"] || {}
      [
        entry["kind"], entry["id"],
        "found=#{found['assignment']}", "expected=#{expected_label['assignment']}",
        "found_reference=#{found['reference']}", "expected_reference=#{expected_label['reference']}",
        "labeller=#{provenance['labeller_id']}", "hierarchical=#{provenance['hierarchical']}",
        "sequence_value=#{provenance['sequence_value']}", "position=#{provenance['position']}"
      ].join("\t")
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
        Kaleidl::Diagnostics.emit(
          code: "KALEIDL_PROFILE_INVALID", severity: "error",
          message: "kaleidl: #{path}: #{e.message}",
          metadata: { "kaleidl.path" => path.to_s },
        )
        status = 1
      end
      status
    end

    # `kaleidl lint`: the profile lint — every finding per profile; exit
    # 1 when any finding is an error. `--sarif` emits the findings as
    # Precono.to_sarif SARIF 2.1.0 JSON.
    def lint(argv)
      format = "text"
      OptionParser.new do |opts|
        opts.banner = "usage: kaleidl lint [--format text|json] [--sarif] PROFILE..."
        opts.on("--format FORMAT", %w[text json], "text (default) or json") { |v| format = v }
        opts.on("--sarif", "print SARIF 2.1.0 JSON (Precono.to_sarif)") { format = "sarif" }
      end.parse!(argv)
      raise Failure.new("usage: kaleidl lint [--format text|json] [--sarif] PROFILE...", 2) if argv.empty?

      profiles = argv.to_h { |path| [path, Kaleidl.load_profile(path)] }
      findings = profiles.transform_values { |profile| Kaleidl.lint(profile) }
      if format == "sarif"
        diagnostics = Kaleidl::Diagnostics.lint_diagnostics(
          findings.values.flatten(1)
        )
        $stdout.puts JSON.generate(Precono.to_sarif(diagnostics))
      elsif format == "json"
        $stdout.puts JSON.generate(findings)
      else
        findings.each do |path, list|
          if list.empty?
            $stdout.puts "#{path}\tok\t0 findings"
          else
            list.each do |finding|
              $stdout.puts "#{path}\t#{finding['severity']}\t#{finding['code']}\t#{finding['instance']}\t#{finding['message']}"
            end
          end
        end
      end
      findings.values.flatten.any? { |finding| finding["severity"] == "error" } ? 1 : 0
    end

    def version
      $stdout.puts "kaleidl #{Kaleidl::VERSION} (engine #{Kaleidl.version})"
      0
    end
  end
end
