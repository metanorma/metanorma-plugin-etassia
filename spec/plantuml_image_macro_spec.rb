# frozen_string_literal: true

require "spec_helper"

# `plantuml_image::file.puml[]` through the model front end: the macro's
# file is rendered by Etassia (SVG) instead of the PlantUML JAR (PNG).
RSpec.describe "Etassia plantuml_image macro through the model front end" do
  include ConvertHelper

  let(:dir) { Dir.mktmpdir("plantuml-macro") }
  let(:images) { File.join(dir, "_plantuml_images") }

  before do
    File.write(File.join(dir, "m.puml"), fixture("named.puml"))
    File.write(File.join(dir, "bad.puml"), "not a diagram")
  end

  after { FileUtils.remove_entry(dir) }

  it "renders the file to an SVG named after the diagram, no PNG" do
    out = expand("plantuml_image::m.puml[id=fig1,width=300,alt=Pic]", dir)

    expect(Dir[File.join(images, "*")].map { |f| File.basename(f) })
      .to eq(["my_diagram.svg"])
    expect(File.read(File.join(images, "my_diagram.svg"))).to include("<svg")
    expect(out).to include("[[fig1]]")
    expect(out).to include("image::_plantuml_images/my_diagram.svg")
    expect(out).to include("[Pic,width=300]")
  end

  it "resolves !include beside the diagram file" do
    FileUtils.mkdir_p(File.join(dir, "sub"))
    File.write(File.join(dir, "sub", "inc.puml"), "Alice -> Bob: from-include")
    File.write(File.join(dir, "sub", "m2.puml"),
               "@startuml\n!include inc.puml\n@enduml")

    out = expand("plantuml_image::sub/m2.puml[]", dir)

    expect(out).to include("image::_plantuml_images/")
    svg = Dir[File.join(images, "*.svg")].first
    expect(File.read(svg)).to include("from-include")
  end

  it "warns and falls back to a listing on a bad diagram" do
    out = nil
    expect { out = expand("plantuml_image::bad.puml[]", dir) }
      .to output(/must start with @start/).to_stderr

    expect(out).to include("[source,plantuml]", "not a diagram")
    expect(out).not_to include("image::")
  end

  it "warns and falls back to a listing on a missing file" do
    out = nil
    expect { out = expand("plantuml_image::nope.puml[]", dir) }
      .to output(/nope\.puml/).to_stderr

    expect(out).to include("[source,plantuml]", "nope.puml")
  end

  it "falls back when processing is disabled" do
    out = nil
    expect do
      out = expand(":plantuml-disabled:\n\nplantuml_image::m.puml[]", dir)
    end.to output(/PlantUML processing disabled/).to_stderr

    expect(out).not_to include("image::")
    expect(out).to include("[source,plantuml]", "@startsalt")
  end

  it "reports a format Etassia cannot render" do
    out = nil
    expect { out = expand("plantuml_image::m.puml[format=png]", dir) }
      .to output(/SVG only/).to_stderr

    expect(out).not_to include("image::")
  end
end
