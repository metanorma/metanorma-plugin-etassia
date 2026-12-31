# frozen_string_literal: true

require "tmpdir"

# Helpers for driving the plugin's model front end over AsciiDoc source.
module ConvertHelper
  # Expands +adoc+ through the plugin's Ceradoc model front-end source
  # preprocessing with a document context rooted at +dir+.
  def expand(adoc, dir, attributes = {}, docfile = nil)
    document = Metanorma::Plugin::Etassia::Model::Document.new(
      base_dir: dir,
      docfile: docfile || File.join(dir, "doc.adoc"),
    )
    attributes.each { |name, value| document.set_attribute(name, value) }
    Metanorma::Plugin::Etassia::Model::Source.new(document).process(adoc)
  end

  def fixture(name)
    File.read(File.join(__dir__, "..", "fixtures", "plantuml", name))
  end

  def plantuml_block(source, attrs = "plantuml")
    "[#{attrs}]\n....\n#{source}\n....\n"
  end
end
