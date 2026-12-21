# frozen_string_literal: true

# Quickstart: load a profile, build a content tree, print its labels.
#
#   bundle exec ruby examples/quickstart.rb
require "kaleidl"

PROFILE = File.expand_path("../vectors/profiles/iso_iec_label_style.yaml", __dir__)

# A profile says how your documents count — .yaml/.yml load as YAML,
# anything else as LML. The loaders return a typed Kaleidl::Profile.
profile = Kaleidl.load_profile(PROFILE)
style = profile.style
puts "style: #{style.name} (#{profile.labeller_names.size} labellers)"

# An element carrying a `context` declares where a labeling scope
# starts; descendants inherit the nearest one.
tree = Kaleidl::ContentElement.new(
  id: "doc", type: "document", context: "DocumentContext",
  children: [
    Kaleidl::ContentElement.new(
      id: "scope", type: "clause", context: "ClauseContext",
      children: [
        Kaleidl::ContentElement.new(
          id: "general", type: "subclause", context: "ClauseContext"
        )
      ]
    )
  ]
)

labels = Kaleidl::Engine.new(profile).label(tree).labels_by_element_id
puts "#{labels['scope'].value} | #{labels['scope'].reference}"
puts "#{labels['general'].value} | #{labels['general'].reference}"
