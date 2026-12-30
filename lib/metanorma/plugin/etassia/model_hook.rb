# frozen_string_literal: true

begin
  require "ceradoc"
rescue LoadError
  # The gem also serves Asciidoctor-only hosts; the model hook registers when
  # Ceradoc is available.
  nil
end

module Metanorma
  module Plugin
    module Etassia
      # Model-front-end entry point: registers the plugin's source
      # preprocessing as a generic Ceradoc before_parse hook. The hook is a
      # no-op unless the model front end has set a document source context,
      # so other Ceradoc uses stay untouched.
      module ModelHook
        HOOK_NAME = "metanorma-plugin-etassia-model"
        CONTEXT_ATTRIBUTE = "etassia_model_document"
        # Ahead of metanorma-plugin-plantuml's model hook (priority 100): the
        # Etassia handlers take over `[plantuml]` and `plantuml_image::`
        # whenever this gem is loaded, independent of gem load order, as the
        # Asciidoctor override preprocessor does for the legacy path.
        PRIORITY = 90

        class << self
          def register!
            return if @registered
            return unless defined?(::Ceradoc::Hooks)

            ::Ceradoc::Hooks.register(:before_parse, priority: PRIORITY,
                                                     name: HOOK_NAME) do |text, format:, **|
              ModelHook.call(text, format)
            end
            @registered = true
          end

          def call(text, format)
            return text unless asciidoc_format?(format)

            context = source_context
            return text unless context

            source_processor.new(document_for(context)).process(text)
          end

          private

          def asciidoc_format?(format)
            %w[asciidoc adoc ascii_doc].include?(format.to_s)
          end

          def source_context
            return unless defined?(::Metanorma::Document::Builder::Source)

            ::Metanorma::Document::Builder::Source.document_context
          end

          def document_for(context)
            context.attributes[CONTEXT_ATTRIBUTE] ||= begin
              require_relative "model/document"
              Model::Document.new(base_dir: context.base_dir,
                                  docfile: context.docfile)
            end
          end

          def source_processor
            require_relative "model/source"
            Model::Source
          end
        end
      end
    end
  end
end

Metanorma::Plugin::Etassia::ModelHook.register!
