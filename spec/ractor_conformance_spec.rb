# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"

# Ractor contract (metanorma-plugin-etassia#22): metanorma compiles
# documents in non-main Ractors, so the plugin's public API has to run
# there.
#
# Every example runs in a child Ruby process: once a process has spawned a
# Ractor, later examples in it can fail on lazy class-level state, so the
# suite process never creates one.
RSpec.describe "Ractor conformance" do
  # Runs the block inside Ractor.new in a fresh process and returns its
  # printed result. Ractor#take became Ractor#value in Ruby 4.0.
  def in_child_ractor(args, body, prelude: "")
    script = +"require \"metanorma-plugin-etassia\"\n"
    script << prelude
    script << "ractor = Ractor.new(#{args.inspect}) { |*a| #{body} }\n"
    script << "print(RUBY_VERSION.start_with?('3.') ? " \
              "ractor.take : ractor.value)\n"

    out, err, status = Open3.capture3(RbConfig.ruby, "-Ilib", "-e", script)
    raise "#{err}#{out}" unless status.success?

    out
  end

  it "expands PlantUML !include in a non-main Ractor" do
    result = in_child_ractor(
      nil,
      'dir = Dir.mktmpdir; ' \
      'File.write(File.join(dir, "inc.puml"), ' \
      '"Alice -> Bob: from-include"); ' \
      'pre = Metanorma::Plugin::Etassia::PlantumlPreprocessor.new([dir]); ' \
      'pre.expand("@startuml\n!include inc.puml\n@enduml")',
      prelude: "require \"tmpdir\"\n",
    )

    expect(result).to eq("@startuml\nAlice -> Bob: from-include\n@enduml")
  end

  it "keeps the diagram output names per Ractor" do
    prelude = <<~'RUBY'
      host = Class.new do
        include Metanorma::Plugin::Etassia::PlantumlRendering
        def unique_name(document, name)
          unique(document, name)
        end
      end.new
      # The main Ractor has already handed out this name.
      host.unique_name(Object.new, "my_diagram")
    RUBY

    body = <<~RUBY
      worker_host = Class.new do
        include Metanorma::Plugin::Etassia::PlantumlRendering
        def unique_name(document, name)
          unique(document, name)
        end
      end.new
      doc = Object.new
      [worker_host.unique_name(doc, "my_diagram"),
       worker_host.unique_name(doc, "my_diagram")].inspect
    RUBY

    result = in_child_ractor(nil, body, prelude: prelude)

    expect(result).to eq('["my_diagram", "my_diagram_2"]')
  end

  it "publishes the processor configs as shareable main-Ractor-only state" do
    prelude = <<~'RUBY'
      Metanorma::Plugin::Etassia.publish_ractor_state!
      Metanorma::Plugin::Etassia.publish_ractor_state!
      [
        Metanorma::Plugin::Etassia::BlockProcessor,
        Metanorma::Plugin::Etassia::PlantumlBlockProcessor,
        Metanorma::Plugin::Etassia::PlantumlImageMacroProcessor,
        Metanorma::Plugin::Etassia::PlantumlOverridePreprocessor,
      ].each do |klass|
        unless Ractor.shareable?(klass.config)
          raise "#{klass} config is not shareable"
        end
      end
    RUBY

    result = in_child_ractor(
      nil,
      "begin; Metanorma::Plugin::Etassia.publish_ractor_state!; :published; " \
      "rescue Ractor::IsolationError; " \
      "[Metanorma::Plugin::Etassia::PlantumlBlockProcessor.config[:name], " \
      "Metanorma::Plugin::Etassia::PlantumlImageMacroProcessor.config[:name], " \
      "Metanorma::Plugin::Etassia::BlockProcessor.config[:name], " \
      "Metanorma::Plugin::Etassia::VERSION].inspect; end",
      prelude: prelude,
    )

    expect(result)
      .to eq('[:plantuml, :plantuml_image, :sirena, "0.1.0"]')
  end
end
