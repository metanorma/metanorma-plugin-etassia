# frozen_string_literal: true

require_relative "../plantuml_renderer"
require_relative "../sirena_renderer"
require_relative "directive_parser"
require_relative "document"

module Metanorma
  module Plugin
    module Etassia
      module Model
        # Source-text preprocessing for the model front end: expands the
        # plugin's `[plantuml]` and `[sirena]` blocks and `plantuml_image::`
        # block macros into AsciiDoc image blocks (listings on failure, a pass
        # block for a failed `[sirena]`), rendering the diagrams with Etassia
        # at expansion time.
        #
        # Ceradoc owns the AsciiDoc syntax; this scanner only tracks delimited
        # blocks and attribute entries so directives inside other blocks are
        # left to the parser.
        class Source
          include PlantumlRenderer
          include SirenaRenderer

          BLOCK_STYLES = %w[plantuml sirena].freeze
          BLOCK_MACROS = %w[plantuml_image].freeze
          NAMED_IMAGE_ATTRS = %w[align float role width height].freeze
          # Only literal/verbatim blocks are opaque to the scanner; the
          # content of compound blocks (example ====, sidebar ****, quote
          # ____, open --) is parsed, so directives inside them expand.
          DELIMITER = /\A([.\-+\/])\1{3,}\z/
          TABLE_DELIMITER = /\A[|,:!]={3,}\z/
          ATTRIBUTE_ENTRY = /\A:(!?[A-Za-z0-9_][\w-]*!?):(?:[ \t]+(.*?))?\s*\z/

          def initialize(document)
            @document = document
          end

          def process(text)
            lines = text.lines
            output = []
            delimiter = nil
            index = 0
            while index < lines.length
              line = lines[index]
              stripped = line.strip

              if delimiter
                output << line
                delimiter = nil if closing_delimiter?(stripped, delimiter)
                index += 1
                next
              end

              if (entry = ATTRIBUTE_ENTRY.match(line.chomp))
                apply_attribute_entry(entry)
                output << line
                index += 1
                next
              end

              if (node = directive_block(lines, index))
                output.concat(render_block(node[:style], node[:source],
                                           node[:attrs]))
                index = node[:next_index]
                next
              end

              if (macro = DirectiveParser.block_macro(line, BLOCK_MACROS))
                output.concat(render_macro(macro[0], macro[1], macro[2]))
                index += 1
                next
              end

              delimiter = opening_delimiter(stripped)
              output << line
              index += 1
            end
            output.join
          end

          private

          def apply_attribute_entry(match)
            name = match[1]
            value = match[2].to_s.strip
            if name.start_with?("!")
              @document.unset_attribute(name[1..])
            elsif name.end_with?("!")
              @document.unset_attribute(name[0...-1])
            else
              @document.set_attribute(name, value)
            end
          end

          def directive_block(lines, index)
            parsed = DirectiveParser.attrlist_line(lines[index])
            return nil unless parsed && BLOCK_STYLES.include?(parsed[0])

            style, attrs = parsed
            fence_line = lines[index + 1]
            return nil unless fence_line && literal_fence?(fence_line)

            fence = fence_line.strip
            close = find_closing_fence(lines, index + 2, fence)
            return nil unless close

            source = lines[(index + 2)...close].map(&:chomp).join("\n")
            {
              style: style,
              source: source,
              attrs: attrs,
              next_index: close + 1,
            }
          end

          def literal_fence?(line)
            line.strip.match?(/\A\.{4,}\z/)
          end

          def find_closing_fence(lines, from, fence)
            (from...lines.length).find do |i|
              closing_fence?(lines[i].strip, fence)
            end
          end

          def closing_fence?(stripped, fence)
            char = fence[0]
            stripped.match?(/\A#{Regexp.escape(char)}{#{fence.length},}\z/)
          end

          def opening_delimiter(stripped)
            return nil if stripped.empty?
            return stripped if TABLE_DELIMITER.match?(stripped)

            match = DELIMITER.match(stripped)
            match && match[0]
          end

          def closing_delimiter?(stripped, delimiter)
            if TABLE_DELIMITER.match?(delimiter)
              stripped.match?(/\A#{Regexp.escape(delimiter[0])}={3,}\z/)
            else
              char = delimiter[0]
              stripped.match?(/\A#{Regexp.escape(char)}{#{delimiter.length},}\z/)
            end
          end

          def render_block(style, source, attrs)
            if style == "sirena"
              render_sirena_block(source, attrs)
            else
              render_plantuml_diagram(source, attrs)
            end
          end

          def render_sirena_block(source, attrs)
            target = render_sirena(@document, source, attrs)
            image_block_lines(target, attrs)
          rescue StandardError => e
            warn "etassia: #{e.message}"
            pass_block_lines("etassia: #{e.message}")
          end

          def render_macro(_name, target, attrs)
            path = resolve_target(target)
            source = ::File.read(path, encoding: "UTF-8")
            render_plantuml_diagram(source, attrs,
                                    extra_dirs: [::File.dirname(path)])
          rescue StandardError => e
            abort_lines(target, attrs, e.message)
          end

          def resolve_target(target)
            base = ::File.dirname(@document.attributes["docfile"] || ".")
            @document.path_resolver.system_path(target, base)
          end

          def render_plantuml_diagram(source, attrs, fallback_text: source,
                                      extra_dirs: [])
            if @document.attr("plantuml-disabled")
              return abort_lines(fallback_text, attrs,
                                 "PlantUML processing disabled")
            end

            through = render_plantuml(@document, source, attrs,
                                      extra_dirs: extra_dirs)
            image_block_lines(through["target"], through)
          rescue StandardError => e
            abort_lines(fallback_text, attrs, e.message)
          end

          def image_block_lines(target, attrs)
            parts = []
            alt = attrs["alt"]
            parts << attribute_value(alt) if present?(alt)
            NAMED_IMAGE_ATTRS.each do |key|
              value = attrs[key]
              parts << "#{key}=#{attribute_value(value)}" if present?(value)
            end
            %w[data-formats data-files].each do |key|
              value = attrs[key]
              parts << "#{key}=#{attribute_value(value)}" if present?(value)
            end

            lines = []
            lines << "[[#{attrs['id']}]]\n" if present?(attrs["id"])
            lines << ".#{attrs['title']}\n" if present?(attrs["title"])
            lines << "image::#{target}[#{parts.join(',')}]\n"
            lines
          end

          def abort_lines(text, attrs, message)
            warn message
            fence = listing_fence(text)
            lines = []
            lines << "[[#{attrs['id']}]]\n" if present?(attrs["id"])
            lines << ".#{attrs['title']}\n" if present?(attrs["title"])
            lines << "[source,plantuml]\n"
            lines << "#{fence}\n"
            lines.concat(text.split("\n", -1).map { |line| "#{line}\n" })
            lines << "#{fence}\n"
            lines
          end

          def pass_block_lines(content)
            fence = "+" * [4, longest_run(content, "+") + 1].max
            lines = ["#{fence}\n"]
            lines.concat(content.split("\n", -1).map { |line| "#{line}\n" })
            lines << "#{fence}\n"
            lines
          end

          def listing_fence(text)
            "-" * [4, longest_run(text, "-") + 1].max
          end

          def longest_run(text, char)
            text.lines.map do |line|
              line.strip[/\A#{Regexp.escape(char)}+/].to_s.length
            end.max || 0
          end

          def present?(value)
            !value.nil? && !value.to_s.empty?
          end

          def attribute_value(value)
            text = value.to_s
            if needs_quoting?(text)
              "\"#{escape_attribute(text)}\""
            else
              text
            end
          end

          def needs_quoting?(text)
            return true if text != text.strip

            text.each_char.any? { |char| ",<>[]\"".include?(char) }
          end

          def escape_attribute(text)
            text.gsub("\\") { "\\\\" }.gsub('"') { '\"' }
          end
        end
      end
    end
  end
end
