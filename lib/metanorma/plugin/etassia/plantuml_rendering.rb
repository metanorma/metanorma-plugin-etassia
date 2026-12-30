# frozen_string_literal: true

require_relative "plantuml_renderer"

module Metanorma
  module Plugin
    module Etassia
      # Asciidoctor host side of the PlantUML rendering: the shared rendering
      # lives in {PlantumlRenderer}; this module emits the image block and the
      # listing fallback through the Asciidoctor processor API.
      module PlantumlRendering
        include PlantumlRenderer

        private

        # Renders `source` and returns the image block; any failure warns and
        # returns a PlantUML listing of `fallback_text` instead.
        # @param extra_dirs [Array<String>] further include directories
        def render_block(parent, source, attrs, fallback_text: source,
                         extra_dirs: [])
          if parent.document.attr("plantuml-disabled")
            return abort(parent, fallback_text, attrs,
                         "PlantUML processing disabled")
          end

          through = render_plantuml(parent.document, source, attrs,
                                    extra_dirs: extra_dirs)
          create_image_block(parent, through)
        rescue StandardError => e
          abort(parent, fallback_text, attrs, e.message)
        end

        def abort(parent, text, attrs, message)
          warn message
          listing_attrs = attrs.reject { |k, _| k.to_s.match?(/^\d+$/) }
          listing_attrs["language"] = "plantuml"
          create_listing_block(parent, text, listing_attrs)
        end
      end
    end
  end
end
