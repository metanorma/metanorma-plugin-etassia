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
            text = line.to_s.chomp.rstrip
            return nil unless text.start_with?("[") && text.end_with?("]")

            inner = text[1...-1]
            return nil if inner.empty?

            parse_attrlist(inner)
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
            text = line.to_s.chomp.rstrip
            sep = text.index("::")
            return nil unless sep

            name = text[0...sep]
            return nil unless name_token?(name) && names.include?(name)

            rest = text[(sep + 2)..].to_s
            open = rest.index("[")
            close = rest.rindex("]")
            return nil unless open && close && close == rest.length - 1

            target = rest[0...open]
            return nil if target.empty? || target[0].strip.empty?

            attrs = {}
            split_tokens(rest[(open + 1)...close]).each do |token|
              parse_attribute_token(token, attrs)
            end
            [name, target.strip, attrs]
          end

          def name_token?(text)
            return false if text.empty?

            allowed = "abcdefghijklmnopqrstuvwxyz0123456789_"
            text.each_char.all? { |char| allowed.include?(char) }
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

            style, suffix = split_style_suffix(token)
            attrs = {}
            merge_shorthand(attrs, suffix)
            [style, attrs]
          end

          # Splits a style token at the first shorthand marker (`#` or `.`):
          # `plantuml#id.role` -> ["plantuml", "#id.role"].
          def split_style_suffix(token)
            cut = [token.index("#"), token.index(".")].compact.min
            return [token.strip, ""] unless cut

            [token[0...cut].strip, token[cut..]]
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
            shorthand_parts(suffix.to_s).each do |part|
              if part.start_with?("#")
                attrs["id"] = attrs["id"] ? "#{attrs['id']}#{part[1..]}" : part[1..]
              else
                role = part[1..]
                attrs["role"] = attrs["role"] ? "#{attrs['role']} #{role}" : role
              end
            end
            attrs
          end

          def shorthand_parts(suffix)
            parts = []
            current = nil
            suffix.each_char do |char|
              if char == "#" || char == "."
                parts << current if current && current.length > 1
                current = +char
              elsif current
                current << char
              end
            end
            parts << current if current && current.length > 1
            parts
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
              unescape(text[1..-2].to_s)
            else
              text
            end
          end

          def unescape(text)
            out = +""
            escaped = false
            escapable = ["\"", "'", "\\"]
            text.each_char do |char|
              if escaped
                out << "\\" unless escapable.include?(char)
                out << char
                escaped = false
              elsif char == "\\"
                escaped = true
              else
                out << char
              end
            end
            out << "\\" if escaped
            out
          end
        end
      end
    end
  end
end
