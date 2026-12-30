# frozen_string_literal: true

require "digest"
require "fileutils"
require "etassia"

module Metanorma
  module Plugin
    module Etassia
      # The `sirena` block's rendering shared by the Asciidoctor processor and
      # the Ceradoc model front end: Etassia renders SVG and the file lands
      # inside the document's images directory. No Asciidoctor types are
      # referenced here.
      module SirenaRenderer
        private

        def render_sirena(document, source, attrs)
          svg = ::Etassia.render(source, format: "svg")
          target = attrs["target"] || "diagram_#{hex_digest(svg)}.svg"
          outdir = images_dir(document)
          path = ::File.expand_path(target, outdir)
          unless path.start_with?("#{outdir}#{::File::SEPARATOR}")
            raise "target '#{target}' is outside the images directory"
          end

          ::FileUtils.mkdir_p(::File.dirname(path))
          ::File.write(path, svg)
          target
        end

        def images_dir(document)
          base = ::File.expand_path(document.attr("docdir") || ".")
          ::File.expand_path(document.attr("imagesdir") || ".", base)
        end

        def hex_digest(str)
          ::Digest::SHA256.hexdigest(str)[0, 12]
        end
      end
    end
  end
end
