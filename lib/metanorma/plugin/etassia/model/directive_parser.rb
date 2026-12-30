# frozen_string_literal: true

module Metanorma
  module Plugin
    module Etassia
      module Model
        # The plugin's directive grammar: AsciiDoc block attribute lists
        # (`[plantuml,format=svg,...]`, `[sirena,target=x.svg]`) and block
        # macro lines (`plantuml_image::file.puml[...]`). Ceradoc owns the
        # rest of the AsciiDoc syntax; only the directives the plugin expands
        # are parsed here.
        module DirectiveParser
          module_function

          def attrlist_line(line)
            match = /\A\[(.+)\]\s*\z/.match(line.to_s.chomp)
            match && parse_attrlist(match[1])
          end

          # Parses the inside of a directive attribute list:
          # `plantuml,format=svg,alt="A figure"`.
          # Returns [style, attrs] (style nil when the list has no style).
          def parse_attrlist(text)
            tokens = split_tokens(text)
            return [nil, {}] if tokens.empty?

            style, attrs = parse_style_token(tokens.shift)
            tokens.each { |token| parse_attribute_token(token, attrs) }
            [style, attrs]
          end

          # Parses a block macro line for one of +names+:
          # `plantuml_image::target[attrs]`. Returns [name, target, attrs] or
          # nil.
          def block_macro(line, names)
            match = /\A([a-z0-9_]+)::([^\[\s][^\[]*)\[(.*)\]\s*\z/.match(
              line.to_s.chomp,
            )
            return nil unless match && names.include?(match[1])

            attrs = {}
            split_tokens(match[3]).each do |token|
              parse_attribute_token(token, attrs)
            end
            [match[1], match[2].strip, attrs]
          end

          def split_tokens(text)
            tokens = []
            current = +""
            quote = nil
            escaped = false
            text.to_s.each_char do |char|
              if escaped
                current << char
                escaped = false
              elsif char == "\\"
                escaped = true
                current << char
              elsif quote
                current << char
                quote = nil if char == quote
              elsif char == '"' || char == "'"
                quote = char
                current << char
              elsif char == ","
                tokens << current.strip
                current = +""
              else
                current << char
              end
            end
            tokens << current.strip
            tokens.reject(&:empty?)
          end

          def parse_style_token(token)
            if token.include?("=")
              name, value = parse_token(token)
              return [nil, name ? { name => value } : {}]
            end

            match = /\A([^#.]+)(.*)\z/.match(token)
            style = match[1].strip
            attrs = {}
            merge_shorthand(attrs, match[2])
            [style, attrs]
          end

          def parse_attribute_token(token, attrs)
            if token.include?("=")
              name, value = parse_token(token)
              attrs[name] = value if name
            elsif token.start_with?("#", ".")
              merge_shorthand(attrs, token)
            end
          end

          def merge_shorthand(attrs, suffix)
            suffix.to_s.scan(/[#.][^#.]+/) do |part|
              if part.start_with?("#")
                attrs["id"] = attrs["id"] ? "#{attrs['id']}#{part[1..]}" : part[1..]
              else
                role = part[1..]
                attrs["role"] = attrs["role"] ? "#{attrs['role']} #{role}" : role
              end
            end
            attrs
          end

          def parse_token(token)
            index = token.index("=")
            return [nil, unquote(token)] unless index

            name = token[0...index].strip
            return [nil, unquote(token)] if name.empty?

            [name, unquote(token[(index + 1)..].strip)]
          end

          def unquote(value)
            text = value.to_s.strip
            if (text.start_with?('"') && text.end_with?('"')) ||
                (text.start_with?("'") && text.end_with?("'"))
              text[1..-2].to_s.gsub(/\\(["'\\])/, '\1')
            else
              text
            end
          end
        end
      end
    end
  end
end
