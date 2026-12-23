# frozen_string_literal: true

require "asciidoctor"
require "digest"

require_relative "block_processor"
require_relative "plantuml_block_processor"
require_relative "plantuml_image_macro_processor"
require_relative "plantuml_override_preprocessor"

module Metanorma
  module Plugin
    module Etassia
      class Extensions
        # AsciiDoc extension registration: the `sirena` block and the
        # drop-in `[plantuml]` block and
        # `plantuml_image::` block macro.
        ::Asciidoctor::Extensions.register do
          block ::Metanorma::Plugin::Etassia::BlockProcessor
          block ::Metanorma::Plugin::Etassia::PlantumlBlockProcessor
          block_macro ::Metanorma::Plugin::Etassia::PlantumlImageMacroProcessor
          preprocessor ::Metanorma::Plugin::Etassia::PlantumlOverridePreprocessor
        end
      end

      # The processors registered above; their Asciidoctor DSL configs
      # (`Processor.config`) are read whenever a processor is instantiated.
      REGISTERED_PROCESSORS = [
        BlockProcessor,
        PlantumlBlockProcessor,
        PlantumlImageMacroProcessor,
        PlantumlOverridePreprocessor,
      ].freeze
      private_constant :REGISTERED_PROCESSORS

      # Ractor contract (metanorma-plugin-etassia#22): the processor
      # registration data is read-only and loaded once. Freeze it deeply so
      # a non-main Ractor can read it. Idempotent; must run in the main
      # Ractor (after load, before workers spawn).
      def self.publish_ractor_state!
        return true unless defined?(Ractor)

        unless Ractor.current == Ractor.main
          raise Ractor::IsolationError,
                "Metanorma::Plugin::Etassia.publish_ractor_state! must run " \
                "in the main Ractor"
        end

        REGISTERED_PROCESSORS.each do |klass|
          Ractor.make_shareable(klass.config)
        end
        shareable = REGISTERED_PROCESSORS.all? do |klass|
          Ractor.shareable?(klass.config)
        end
        raise("Metanorma::Plugin::Etassia processor configs are not " \
              "Ractor-shareable") unless shareable

        true
      end
    end
  end
end

# Freeze the read-only processor configs at load time for worker Ractors.
Metanorma::Plugin::Etassia.publish_ractor_state!
