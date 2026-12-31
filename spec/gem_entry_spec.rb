# frozen_string_literal: true

require "open3"
require "rbconfig"

RSpec.describe "metanorma-plugin-etassia gem entry point" do
  let(:lib) { File.expand_path("../lib", __dir__) }

  def run_ruby(code)
    Open3.capture2e(RbConfig.ruby, "-I", lib, "-e", code)
  end

  it "loads the plugin when required by gem name" do
    out, status = run_ruby(<<~RUBY)
      require "metanorma-plugin-etassia"
      puts [
        defined?(Metanorma::Plugin::Etassia::ModelHook),
        Metanorma::Plugin::Etassia::VERSION,
      ].inspect
    RUBY

    expect(status).to be_success, out
    expect(out.lines.last.strip).to eq('["constant", "0.1.0"]')
  end

  it "loads the gem without Asciidoctor" do
    out, status = run_ruby(<<~RUBY)
      require "metanorma-plugin-etassia"
      puts defined?(::Asciidoctor).inspect
    RUBY

    expect(status).to be_success, out
    expect(out.lines.last.strip).to eq("nil")
  end
end
