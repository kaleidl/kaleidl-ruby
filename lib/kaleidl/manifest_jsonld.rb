# frozen_string_literal: true

require "json"

module Kaleidl
  # The JSON-LD projection of the label manifest
  # (kaleidl/kaleidl-ruby#169, schema `kaleidl-label-manifest-jsonld/1`):
  # the manifest's provenance records projected into a deterministic
  # JSON-LD document for standards-as-data pipelines and agents. Derived
  # only — it adds no labeling semantics; its `labels` array carries one
  # ElementLabel per manifest record, in manifest order.
  module ManifestJsonld
    # The schema tag of the JSON-LD envelope.
    SCHEMA = "kaleidl-label-manifest-jsonld/1"

    # The fixed JSON-LD context: the kaleidl vocabulary and `labels`
    # ordered as a list.
    CONTEXT = {
      "@vocab" => "https://www.kaleidl.org/ns#",
      "labels" => { "@container" => "@list" }.freeze,
    }.freeze

    # The envelope an empty manifest serializes to, written out verbatim:
    # JSON.pretty_generate renders an empty array differently before Ruby
    # 3.4 (the same quirk {Result#manifest_json} short-circuits), so the
    # empty envelope must not depend on it.
    EMPTY_JSON = <<~JSON.freeze
      {
        "@context": {
          "@vocab": "#{CONTEXT['@vocab']}",
          "labels": {
            "@container": "#{CONTEXT['labels']['@container']}"
          }
        },
        "@type": "LabelManifest",
        "schema": "#{SCHEMA}",
        "labels": []
      }
    JSON

    module_function

    # Projects +manifest+ (the manifest Hash: element id -> provenance
    # record, in manifest order) as a frozen, Ractor-shareable JSON-LD
    # envelope Hash. Key order is fixed for byte-for-byte parity: top
    # level +@context+, +@type+, +schema+, +labels+; each ElementLabel
    # +@type+, +element+, +assignment+, +reference+, +hierarchical+,
    # +sequence_value+, +position+, +labeller_id+, +anchor+.
    def project(manifest)
      envelope = {
        "@context" => CONTEXT,
        "@type" => "LabelManifest",
        "schema" => SCHEMA,
        "labels" => manifest.map { |id, record| element_label(id, record) },
      }
      RactorSupport.deep_freeze(envelope)
    end

    # The JSON-LD envelope of +manifest+ as pretty-printed JSON (2-space
    # indent) with a trailing newline, frozen. An empty manifest emits
    # {EMPTY_JSON} — the envelope with `"labels": []` — on every Ruby
    # version, regardless of how JSON.pretty_generate renders an empty
    # array.
    def serialize(manifest)
      return EMPTY_JSON if manifest.empty?

      "#{JSON.pretty_generate(project(manifest))}\n".freeze
    end

    # One manifest record projected as an ElementLabel entry, its
    # member names and types the record's own (+anchor+ is always
    # present, null when absent).
    def element_label(id, record)
      {
        "@type" => "ElementLabel",
        "element" => id,
        "assignment" => record["assignment"],
        "reference" => record["reference"],
        "hierarchical" => record["hierarchical"],
        "sequence_value" => record["sequence_value"],
        "position" => record["position"],
        "labeller_id" => record["labeller_id"],
        "anchor" => record["anchor"],
      }
    end
  end
end
