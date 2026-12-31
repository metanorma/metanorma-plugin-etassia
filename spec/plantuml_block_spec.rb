# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Etassia [plantuml] block through the model front end" do
  include ConvertHelper

  let(:dir) { Dir.mktmpdir("plantuml-block") }
  let(:images) { File.join(dir, "_plantuml_images") }

  after { FileUtils.remove_entry(dir) }

  def block(source, attrs = "plantuml")
    plantuml_block(source, attrs)
  end

  def svgs
    Dir[File.join(images, "*.svg")].map { |f| File.basename(f) }.sort
  end

  describe "relative docfile (as metanorma passes it)" do
    it "renders under the working directory instead of aborting" do
      Dir.chdir(dir) do
        out = expand(block(fixture("simple.puml")), dir,
                     { "imagesdir" => "images" }, "doc.adoc")

        expect(out).to include("image::../_plantuml_images/")
        expect(Dir.glob(File.join(images, "*.svg")).size).to eq(1)
      end
    end
  end

  describe "rendering" do
    it "writes an SVG under _plantuml_images and emits an image" do
      out = expand(block(fixture("simple.puml")), dir)
      files = Dir.glob(File.join(images, "plantuml_*.svg"))

      expect(files.size).to eq(1)
      expect(File.read(files.first)).to include("<svg")
      expect(out).to include("image::_plantuml_images/plantuml_")
      expect(out).to include(".svg[")
    end

    it "names the file after the @startsalt argument" do
      out = expand(block(fixture("named.puml")), dir)

      expect(File.exist?(File.join(images, "my_diagram.svg"))).to be true
      expect(out).to include("image::_plantuml_images/my_diagram.svg[")
    end

    it "uses plantuml-image-format when no format is given" do
      expand(block(fixture("simple.puml")), dir,
             "plantuml-image-format" => "svg")

      expect(Dir.glob(File.join(images, "*.svg")).size).to eq(1)
    end

    it "accepts format=svg" do
      expand(block(fixture("named.puml"), "plantuml,format=svg"), dir)
      expect(File.exist?(File.join(images, "my_diagram.svg"))).to be true
    end

    it "accepts formats=svg" do
      expand(block(fixture("named.puml"), 'plantuml,formats="svg"'), dir)
      expect(File.exist?(File.join(images, "my_diagram.svg"))).to be true
    end

    it "passes id, title, width and alt through to the image" do
      out = expand(
        block(fixture("simple.puml"),
              'plantuml,id=fig1,title="My Title",width=300,alt="A figure"'),
        dir,
      )

      expect(out).to include("[[fig1]]")
      expect(out).to include(".My Title")
      expect(out).to include("[A figure,width=300]")
    end

    it "renders @startuml sequence diagrams through Etassia's PlantUML " \
       "notation" do
      out = expand(block("@startuml\nAlice -> Bob: hi\n" \
                         "Bob --> Alice: ok\n@enduml"), dir)

      expect(out).to include("image::")
      expect(Dir[File.join(images, "*.svg")].first)
        .to satisfy { |f| File.read(f).include?("Alice") }
    end

    it "makes the target relative to imagesdir" do
      out = expand(block(fixture("named.puml")), dir, "imagesdir" => "out")

      expect(out)
        .to include("image::../_plantuml_images/my_diagram.svg")
    end
  end

  describe "output names (Etassia's diagram name)" do
    it "uses the (id=NAME) form of the opener" do
      expand(block("@startuml(id=my_id)\nAlice -> Bob: hi\n@enduml"), dir)
      expect(svgs).to eq(["my_id.svg"])
    end

    it "finds the name after leading comment lines" do
      expand(block("' note\n@startuml spaced name\nAlice -> Bob: hi\n" \
                   "@enduml"), dir)
      expect(svgs).to eq(["spaced_name.svg"])
    end

    it "keeps a hostile name inside the images directory" do
      expand(block("@startuml ../../evil/x\nAlice -> Bob: hi\n@enduml"), dir)

      expect(svgs.size).to eq(1)
      expect(svgs.first).not_to include("/")
      expect(Dir[File.join(dir, "**", "*.svg")].map { |f| File.dirname(f) }.uniq)
        .to eq([images])
    end

    it "falls back to a timestamp when the name sanitises to nothing" do
      expand(block("@startuml ///\nAlice -> Bob: hi\n@enduml"), dir)
      expect(svgs.first).to match(/\Aplantuml_\d+_\d+_\d+\.svg\z/)
    end

    it "gives two blocks with one name two files" do
      two = [block(fixture("named.puml")),
             block(fixture("named.puml"))].join("\n")
      expand(two, dir)
      expect(svgs).to eq(%w[my_diagram.svg my_diagram_2.svg])
    end
  end

  describe "graceful abort" do
    it "falls back to a plantuml listing when processing is disabled" do
      out = nil
      expect do
        out = expand(block(fixture("simple.puml")), dir,
                     "plantuml-disabled" => "")
      end.to output(/PlantUML processing disabled/).to_stderr

      expect(out).to include("[source,plantuml]", "@startsalt")
      expect(out).not_to include("image::")
    end

    it "falls back for a source with no @start directive" do
      out = nil
      expect { out = expand(block("A -> B"), dir) }
        .to output(/must start with @start/).to_stderr

      expect(out).to include("[source,plantuml]", "A -> B")
    end

    it "falls back for a missing @end directive" do
      expect { expand(block("@startsalt\n{\n}\n"), dir) }
        .to output(/without matching @endsalt/).to_stderr
    end

    it "falls back, naming the limit, for formats Etassia cannot produce" do
      out = nil
      expect do
        out = expand(block(fixture("simple.puml"), "plantuml,format=png"), dir)
      end.to output(/SVG only/).to_stderr

      expect(out).to include("@startsalt")
      expect(Dir.glob(File.join(images, "*"))).to be_empty
    end

    it "renders the SVG of a mixed formats list and warns about the rest" do
      out = nil
      expect do
        out = expand(block(fixture("simple.puml"), 'plantuml,formats="svg,png"'),
                     dir)
      end.to output(/SVG only.*png/m).to_stderr

      expect(out).to include("image::")
      expect(Dir.glob(File.join(images, "*.svg")).size).to eq(1)
      expect(Dir.glob(File.join(images, "*.png"))).to be_empty
    end
  end
end
