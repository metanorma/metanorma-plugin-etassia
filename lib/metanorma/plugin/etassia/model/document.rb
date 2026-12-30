# frozen_string_literal: true

module Metanorma
  module Plugin
    module Etassia
      module Model
        # The document context the model front end exposes to the plugin's
        # source preprocessing: the document attributes declared in the source,
        # the document paths, and the path resolver surface the plugin's
        # rendering code reads from an Asciidoctor document.
        #
        # One instance is kept per source parse in the source context's
        # attributes, so attribute entries and the document paths are shared
        # across the document and its includes.
        class Document
          attr_reader :attributes, :base_dir, :docfile

          def initialize(base_dir: nil, docfile: nil)
            @base_dir = base_dir && File.expand_path(base_dir)
            @docfile = docfile && File.expand_path(docfile)
            @docfile ||= @base_dir && File.join(@base_dir, "document.adoc")
            @attributes = {}
            @attributes["docfile"] = @docfile if @docfile
            @attributes["docdir"] ||=
              (@docfile && File.dirname(@docfile)) || @base_dir || Dir.pwd
          end

          def attr(name, default = nil)
            key = name.to_s
            return attributes[key] if attributes.key?(key)

            alternate = key.include?("-") ? key.tr("-", "_") : key.tr("_", "-")
            return attributes[alternate] if attributes.key?(alternate)

            default
          end

          def set_attribute(name, value)
            attributes[name.to_s] = value.to_s
          end

          def unset_attribute(name)
            attributes.delete(name.to_s)
          end

          def path_resolver
            self
          end

          def system_path(file, base = nil)
            root = base.to_s.empty? ? @base_dir.to_s : base.to_s
            root = File.expand_path(root, @base_dir.to_s) if
              @base_dir && !absolute_path?(root)
            File.expand_path(file.to_s, root.empty? ? Dir.pwd : root)
          end

          private

          def absolute_path?(path)
            path.start_with?("/") || path.match?(/\A[A-Za-z]:[\\\/]/)
          end
        end
      end
    end
  end
end
