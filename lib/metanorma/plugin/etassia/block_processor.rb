# frozen_string_literal: true

require "asciidoctor"
require_relative "sirena_renderer"

module Metanorma
  module Plugin
    module Etassia
      # Renders diagram blocks through Etassia, the pure-Ruby diagram
      # interpreter. Drop-in for the `[plantuml]` block of
      # metanorma-plugin-plantuml: same block name, same format options,
      # no Java and no external renderer.
      class BlockProcessor < ::Asciidoctor::Extensions::BlockProcessor
        include SirenaRenderer

        use_dsl
        named :sirena
        on_context :literal
        parse_content_as :raw

        def process(parent, reader, attrs)
          source = reader.source

          image_path = render_sirena(parent.document, source, attrs)
          create_image_block(parent, image_path, attrs)
        rescue StandardError => e
          warn "etassia: #{e.message}"
          create_pass_block(parent, "etassia: #{e.message}", attrs)
        end

        private

        def create_image_block(parent, path, attrs)
          attrs["target"] = path
          ::Asciidoctor::Block.new(parent, :image, content_model: :empty,
                                                   attributes: attrs)
        end

        def create_pass_block(parent, content, attrs)
          ::Asciidoctor::Block.new(parent, :pass, content_model: :raw,
                                                  source: content)
        end
      end
    end
  end
end
