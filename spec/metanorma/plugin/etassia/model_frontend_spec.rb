# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "tmpdir"
require "metanorma"
require "metanorma/document/builder"
require "metanorma/document/builder/source"
require "metanorma/plugin/etassia/model/directive_parser"
require "metanorma/plugin/etassia/model/document"
require "metanorma/plugin/etassia/model/source"

# Exercises the Ceradoc model front end: no Asciidoctor extension, block
# processor or document is involved; the plugin's before_parse hook expands
# `[plantuml]`, `[sirena]` and `plantuml_image::` into AsciiDoc image blocks
# rendered by Etassia.
RSpec.describe "metanorma-plugin-etassia model front end" do
  let(:dir) { Dir.mktmpdir("etassia-model") }
  let(:docfile) { File.join(dir, "doc.adoc") }

  after { FileUtils.remove_entry(dir) }

  def parse(source, base_dir: dir, docfile: docfile)
    Metanorma::Document::Builder::Source.parse(
      source,
      format: :asciidoc,
      base_dir: base_dir,
      docfile: docfile,
      resolve_includes: true,
    )
  end

  def nodes_of(document, klass)
    collector = Ceradoc::Visitor::Collector.new(klass)
    document.accept(collector)
    collector.items
  end

  def images(document)
    nodes_of(document, Ceradoc::CoreModel::Image)
  end

  def source_blocks(document)
    nodes_of(document, Ceradoc::CoreModel::SourceBlock)
  end

  def pass_blocks(document)
    nodes_of(document, Ceradoc::CoreModel::PassBlock)
  end

  def copy_fixture(name)
    FileUtils.copy_file(
      File.join(__dir__, "..", "..", "..", "fixtures", "model", name),
      File.join(dir, name),
    )
  end

  describe Metanorma::Plugin::Etassia::Model::DirectiveParser do
    it "parses a style and named attributes, unquoting values" do
      style, attrs = described_class.attrlist_line(
        "[sirena,target=a.svg,width=300,alt=\"A figure, with comma\"]\n",
      )

      expect(style).to eq("sirena")
      expect(attrs).to eq(
        "target" => "a.svg", "width" => "300",
        "alt" => "A figure, with comma"
      )
    end

    it "parses a plantuml_image block macro line" do
      macro = described_class.block_macro(
        "plantuml_image::sub/d.puml[id=fig1,width=300,alt=Pic]\n",
        %w[plantuml_image],
      )

      expect(macro).to eq(
        ["plantuml_image", "sub/d.puml",
         { "id" => "fig1", "width" => "300", "alt" => "Pic" }]
      )
    end
  end

  describe Metanorma::Plugin::Etassia::Model::Document do
    it "carries the document paths and source attributes" do
      document = described_class.new(base_dir: dir, docfile: docfile)
      document.set_attribute("plantuml-image-format", "svg")

      expect(document.attributes["docfile"]).to eq(docfile)
      expect(document.attributes["docdir"]).to eq(dir)
      expect(document.attr("plantuml-image-format")).to eq("svg")
      expect(document.attr("plantuml_image_format")).to eq("svg")
    end
  end

  describe "source preprocessing" do
    it "leaves directives inside other delimited blocks untouched" do
      source = <<~ADOC
        = Doc

        ----
        [plantuml]
        ....
        @startuml
        A -> B
        @enduml
        ....
        ----
      ADOC

      document = parse(source)

      expect(images(document)).to be_empty
      literal = source_blocks(document).first
      expect(literal.content).to include("[plantuml]")
    end

    it "renders a [plantuml] block to an SVG named after the diagram" do
      source = <<~ADOC
        = Doc
        :imagesdir: images

        == Clause

        [plantuml,width=300,alt="A diagram",title="My Title"]
        ....
        @startsalt my diagram
        {
            hi
        }
        @endsalt
        ....
      ADOC

      document = parse(source)
      rendered = images(document)

      expect(rendered.size).to eq(1)
      image = rendered.first
      expect(image.src).to eq("../_plantuml_images/my_diagram.svg")
      expect(image.alt).to eq("A diagram")
      expect(image.width).to eq("300")
      expect(image.title).to eq("My Title")
      svg = File.join(dir, "_plantuml_images", "my_diagram.svg")
      expect(File).to exist(svg)
      expect(File.read(svg)).to include("<svg")
    end

    it "gives two named diagrams two files" do
      block = <<~ADOC
        [plantuml]
        ....
        @startsalt my diagram
        {
            hi
        }
        @endsalt
        ....
      ADOC
      source = "= Doc\n\n#{block}\n#{block}\n"

      document = parse(source)

      expect(images(document).size).to eq(2)
      files = Dir.glob(File.join(dir, "_plantuml_images", "*.svg"))
        .map { |path| File.basename(path) }.sort
      expect(files).to eq(%w[my_diagram.svg my_diagram_2.svg])
    end

    it "renders a plantuml_image macro and includes beside the file" do
      FileUtils.mkdir_p(File.join(dir, "sub"))
      File.write(File.join(dir, "sub", "inc.puml"),
                 "Alice -> Bob: from-include")
      File.write(File.join(dir, "sub", "m2.puml"),
                 "@startuml\n!include inc.puml\n@enduml")
      source = "= Doc\n\nplantuml_image::sub/m2.puml[]\n"

      document = parse(source)
      rendered = images(document)

      expect(rendered.size).to eq(1)
      svg_path = File.join(dir, rendered.first.src)
      expect(File.read(svg_path)).to include("from-include")
    end

    it "falls back to a listing for a missing macro file" do
      source = "= Doc\n\nplantuml_image::nope.puml[]\n"

      document = nil
      expect { document = parse(source) }
        .to output(/nope\.puml/).to_stderr

      block = source_blocks(document).first
      expect(block.language).to eq("plantuml")
      expect(block.content).to eq("nope.puml")
    end

    it "falls back when processing is disabled" do
      source = <<~ADOC
        = Doc
        :plantuml-disabled:

        [plantuml]
        ....
        @startsalt
        {
            hi
        }
        @endsalt
        ....
      ADOC

      document = nil
      expect { document = parse(source) }
        .to output(/PlantUML processing disabled/).to_stderr

      expect(images(document)).to be_empty
      block = source_blocks(document).first
      expect(block.language).to eq("plantuml")
      expect(block.content).to include("@startsalt")
    end

    it "lists the source when processing a macro is disabled" do
      copy_fixture("diagram.puml")
      source = "= Doc\n:plantuml-disabled:\n\nplantuml_image::diagram.puml[]\n"

      document = nil
      expect { document = parse(source) }
        .to output(/PlantUML processing disabled/).to_stderr

      block = source_blocks(document).first
      expect(block.content).to include("@startsalt")
    end

    it "falls back on a source with no @start directive" do
      source = "= Doc\n\n[plantuml]\n....\nA -> B\n....\n"

      document = nil
      expect { document = parse(source) }
        .to output(/must start with @start/).to_stderr

      block = source_blocks(document).first
      expect(block.language).to eq("plantuml")
      expect(block.content).to eq("A -> B")
    end

    it "falls back on a format Etassia cannot produce" do
      source = <<~ADOC
        = Doc

        [plantuml,format=png]
        ....
        @startsalt
        {
            hi
        }
        @endsalt
        ....
      ADOC

      document = nil
      expect { document = parse(source) }
        .to output(/SVG only/).to_stderr

      expect(images(document)).to be_empty
      block = source_blocks(document).first
      expect(block.content).to include("@startsalt")
      expect(Dir.glob(File.join(dir, "_plantuml_images", "*"))).to be_empty
    end

    it "renders the SVG of a mixed formats list and warns about the rest" do
      source = <<~ADOC
        = Doc

        [plantuml,formats="svg,png"]
        ....
        @startsalt
        {
            hi
        }
        @endsalt
        ....
      ADOC

      document = nil
      expect { document = parse(source) }
        .to output(/SVG only.*png/m).to_stderr

      expect(images(document).size).to eq(1)
      expect(Dir.glob(File.join(dir, "_plantuml_images", "*.svg")).size)
        .to eq(1)
      expect(Dir.glob(File.join(dir, "_plantuml_images", "*.png"))).to be_empty
    end

    it "renders a [sirena] block with a digest name" do
      source = <<~ADOC
        = Doc

        [sirena,format=png]
        ....
        graph TD
          A-->B
        ....
      ADOC

      document = parse(source)
      rendered = images(document)

      expect(rendered.size).to eq(1)
      expect(rendered.first.src).to match(/\Adiagram_\h{12}\.svg\z/)
      expect(Dir.glob(File.join(dir, "diagram_*.svg")).size).to eq(1)
    end

    it "creates a missing imagesdir for a targeted [sirena] block" do
      source = <<~ADOC
        = Doc
        :imagesdir: img

        [sirena,target=a.svg,width=200,alt="Sirena"]
        ....
        graph TD
          A-->B
        ....
      ADOC

      document = parse(source)
      image = images(document).first

      expect(image.src).to eq("a.svg")
      expect(image.alt).to eq("Sirena")
      expect(image.width).to eq("200")
      expect(File).to exist(File.join(dir, "img", "a.svg"))
    end

    it "refuses a [sirena] target outside the images directory" do
      source = <<~ADOC
        = Doc

        [sirena,target=../esc.svg]
        ....
        graph TD
          A-->B
        ....
      ADOC

      document = nil
      expect { document = parse(source) }
        .to output(/outside the images directory/).to_stderr

      expect(images(document)).to be_empty
      expect(File).not_to exist(File.join(File.dirname(dir), "esc.svg"))
      pass_block = pass_blocks(document).first
      expect(pass_block.content)
        .to include("etassia: target '../esc.svg' is outside the images directory")
    end
  end

  describe "hook registration" do
    it "registers ahead of the PlantUML plugin's model hook priority" do
      hook = Ceradoc::Hooks.list(:before_parse)
        .find { |h| h[:id] == "metanorma-plugin-etassia-model" }

      expect(hook).not_to be_nil
      expect(hook[:priority]).to eq(90)
      expect(hook[:priority]).to be < 100
    end

    it "loads the model hook file without loading Asciidoctor" do
      lib = File.expand_path("../../../lib", __dir__)
      out, err, status = Open3.capture3(
        RbConfig.ruby, "-I", lib, "-e",
        'require "metanorma/plugin/etassia/model_hook"; ' \
        'print defined?(::Asciidoctor).inspect'
      )

      expect(status).to be_success, err
      expect(out).to eq("nil")
    end
  end

  describe "Metanorma::Compile with frontend: :model" do
    it "compiles a fixture document to semantic XML with rendered figures" do
      copy_fixture("diagram.puml")
      source = File.join(dir, "document.adoc")
      copy_fixture("etassia_document.adoc")
      FileUtils.mv(File.join(dir, "etassia_document.adoc"), source)

      compile = Metanorma::Compile.new
      compile.compile(
        source,
        type: :standoc,
        frontend: :model,
        extension_keys: [:xml],
        agree_to_terms: true,
        install_fonts: false,
      )

      expect(compile.errors).to be_empty
      xml = File.read(File.join(dir, "document.xml"))
      expect(xml.scan("<image ").size).to eq(2)
      expect(xml).to include("_plantuml_images/")
      expect(xml).to include('mimetype="image/svg+xml"')
      # The [plantuml] block lands in <docdir>/_plantuml_images; the
      # [sirena] block lands in the document's imagesdir.
      expect(Dir.glob(File.join(dir, "_plantuml_images", "*.svg")).size)
        .to eq(1)
      expect(Dir.glob(File.join(dir, "images", "*.svg")).size).to eq(1)
    end
  end
end
