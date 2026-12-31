# frozen_string_literal: true

require "fileutils"
require "pathname"
require "etassia"
require "etassia/notation/plantuml"
require_relative "plantuml_preprocessor"

module Metanorma
  module Plugin
    module Etassia
      # Rendering for the Ceradoc model front end: format selection and
      # validation, include expansion, Etassia rendering, output naming, and
      # the image attributes of the emitted image block. No Asciidoctor types
      # are referenced here.
      module PlantumlRenderer
        KNOWN_FORMATS = %w[png svg pdf txt eps].freeze
        RENDERABLE_FORMATS = %w[svg].freeze
        DEFAULT_FORMAT = "svg"
        IMAGE_ATTRS = %w[id align float title role width height alt].freeze
        IMAGES_SUBDIR = "_plantuml_images"
        MAX_NAME_LENGTH = 100

        private

        # Renders +source+ in every renderable format requested and returns
        # the image block attributes (target, data-formats, data-files).
        def render_plantuml(document, source, attrs, extra_dirs: [])
          formats = renderable(parse_formats(attrs, document))
          validate_source(source)
          stem = base_name(document, source)
          files = formats.map do |format|
            generate_file(document, source, format, attrs, stem, extra_dirs)
          end
          image_attrs(attrs, files, formats)
        end

        def parse_formats(attrs, document)
          requested = if attrs["formats"]
                        attrs["formats"].split(",").map { |f| normalise(f) }
                      elsif attrs["format"]
                        [normalise(attrs["format"])]
                      else
                        [normalise(document.attr("plantuml-image-format") ||
                                   DEFAULT_FORMAT)]
                      end
          known = requested.select { |f| KNOWN_FORMATS.include?(f) }
          known.empty? ? [DEFAULT_FORMAT] : known
        end

        # Drops (with a warning) the formats Etassia cannot produce so the
        # others still render; raises when none is left.
        def renderable(formats)
          kept, dropped = formats.partition do |f|
            RENDERABLE_FORMATS.include?(f)
          end
          dropped.each { |f| warn unsupported(f) } unless kept.empty?
          raise unsupported(dropped.first) if kept.empty?

          kept
        end

        def unsupported(format)
          "Etassia renders SVG only; format '#{format}' is unsupported"
        end

        def normalise(format)
          format.to_s.strip.downcase
        end

        def generate_file(document, source, format, attrs, stem, extra_dirs)
          unless RENDERABLE_FORMATS.include?(format)
            raise unsupported(format)
          end

          svg = ::Etassia.render(preprocess(source, document, attrs,
                                           extra_dirs))
          localdir, relative = output_dirs(document)
          filename = "#{stem}.#{format}"
          ::File.write(::File.join(localdir, IMAGES_SUBDIR, filename), svg)
          ::File.join(relative, filename)
        end

        def preprocess(source, document, attrs, extra_dirs)
          dirs = [localdir(document), *include_dirs(document, attrs),
                  *extra_dirs]
          PlantumlPreprocessor.new(dirs).expand(source)
        end

        # `includedirs` (block) and `plantuml-includedirs` (document) are
        # semicolon-separated and relative to the document directory.
        def include_dirs(document, attrs)
          base = localdir(document)
          [document.attr("plantuml-includedirs"), attrs["includedirs"]]
            .compact.flat_map { |list| list.split(";") }
            .map(&:strip).reject(&:empty?)
            .map { |dir| ::File.expand_path(dir, base) }
        end

        def validate_source(source)
          match = source.match(/^@start(\w+)/i)
          unless match
            raise "PlantUML content must start with @start... directive!"
          end

          return if source.downcase.include?("@end#{match[1].downcase}")

          raise "@start#{match[1].downcase} without matching " \
                "@end#{match[1].downcase} in PlantUML!"
        end

        # The file stem for one diagram: its PlantUML name, sanitised, made
        # unique within the document; a timestamp when it has no usable name.
        def base_name(document, source)
          name = sanitize(::Etassia::Notation::PlantUML::DiagramName
                            .read(source).to_s)
          if name.empty?
            return "plantuml_#{Time.now.strftime('%Y%m%d_%H%M%S_%L')}"
          end

          unique(document, name)
        end

        def unique(document, name)
          # Output names handed out so far, per document, so two diagrams
          # that share a name get distinct files. Per Ractor: the WeakMap
          # is not shareable and a document is used in the Ractor that
          # created it.
          names = (::Ractor.current[:metanorma_plugin_etassia_used_names] ||=
                     ::ObjectSpace::WeakMap.new)
          used = (names[document] ||= [])
          candidate = name
          suffix = 1
          candidate = "#{name}_#{suffix += 1}" while used.include?(candidate)
          used << candidate
          candidate
        end

        # The name is untrusted (`../x`, slashes, quotes): only word
        # characters, `-` and `.` survive, so the result stays one file name
        # inside the images directory.
        def sanitize(name)
          cleaned = name.delete_prefix('"').delete_suffix('"')
                        .delete_prefix("'").delete_suffix("'")
                        .gsub(/[^\w\-.]/, "_").gsub(/\.{2,}/, ".")
                        .gsub(/_{2,}/, "_")
          cleaned = cleaned.gsub(/\A[_.-]+(?=.)|(?<=.)[_.-]+\z/, "")
          cleaned = cleaned[0, MAX_NAME_LENGTH]
          cleaned.match?(/\A[.\-_]*\z/) ? "" : cleaned
        end

        # Returns [absolute dir that contains _plantuml_images, that
        # subdir's path relative to the document's imagesdir].
        def output_dirs(document)
          localdir = localdir(document)
          unless ::File.writable?(localdir)
            raise "Destination directory #{localdir} not writable for " \
                  "PlantUML!"
          end

          target = ::Pathname.new(::File.join(localdir, IMAGES_SUBDIR))
          target.mkpath
          base = imagesdir(document, localdir)
          [localdir, relative_path(target.to_s, base)]
        end

        # Pathname#relative_path_from reads Pathname::SAME_PATHS, a mutable
        # constant that a worker Ractor cannot reach (Ractor::IsolationError);
        # the relative path is computed from the expanded path segments
        # instead.
        def relative_path(target, base)
          target_parts = File.expand_path(target.to_s).split(File::SEPARATOR)
          base_parts = File.expand_path(base.to_s).split(File::SEPARATOR)
          return target.to_s if target_parts.first != base_parts.first

          common = 0
          common += 1 while common < target_parts.size &&
            common < base_parts.size &&
            target_parts[common] == base_parts[common]
          parts = Array.new(base_parts.size - common, "..") +
            target_parts[common, target_parts.size - common]
          parts.empty? ? "." : File.join(*parts)
        end

        def localdir(document)
          attrs = document.attributes
          dir = attrs["docfile"] && ::File.dirname(attrs["docfile"])
          ::File.expand_path(dir || attrs["docdir"] || attrs["localdir"] || ".")
        end

        def imagesdir(document, localdir)
          dir = document.attr("imagesdir")
          return localdir unless dir
          return dir if ::Pathname.new(dir).absolute?

          ::File.expand_path(dir, localdir)
        end

        def image_attrs(attrs, files, formats)
          through = IMAGE_ATTRS.each_with_object({}) do |key, memo|
            memo[key] = attrs[key] if attrs.key?(key)
          end
          through["target"] = files.first
          if files.length > 1
            through["data-formats"] = formats.join(",")
            through["data-files"] = files.join(",")
          end
          through
        end
      end
    end
  end
end
