# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma"
require "metanorma/document/builder"
require "metanorma/document/builder/source"

# The real flavour: metanorma compiles a document with an unchanged
# `[plantuml]` block through the model front end, where this gem's
# before_parse hook (priority 90) expands it through Etassia (no PlantUML
# processing-instruction in the output, and no Java involved).
RSpec.describe "Metanorma model-front-end compile with " \
               "metanorma-plugin-etassia loaded" do
  let(:dir) { Dir.mktmpdir("plantuml-flavor") }
  let(:docfile) { File.join(dir, "doc.adoc") }
  let(:adoc) do
    <<~ADOC
      = Doc
      :nodoc:
      :no-isobib:
      :imagesdir: images

      == Clause

      [plantuml]
      ....
      @startsalt
      {
        hi
      }
      @endsalt
      ....
    ADOC
  end

  after { FileUtils.remove_entry(dir) }

  it "renders an unchanged [plantuml] block through Etassia" do
    File.write(docfile, adoc)
    compile = Metanorma::Compile.new
    compile.compile(docfile, type: :standoc, frontend: :model,
                            extension_keys: [:xml], agree_to_terms: true,
                            install_fonts: false)

    expect(compile.errors).to be_empty
    xml = File.read(File.join(dir, "doc.xml"))
    svg = Dir[File.join(dir, "_plantuml_images", "*.svg")]
    expect(svg.size).to eq(1)
    expect(File.read(svg.first)).to include("<svg", ">hi</text>")
    expect(xml).to include("_plantuml_images/")
    expect(xml).not_to include("<?plantuml")
  end
end
