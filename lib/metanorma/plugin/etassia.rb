# frozen_string_literal: true

require_relative "etassia/version"
require_relative "etassia/model_hook"

begin
  require "asciidoctor"
  require_relative "etassia/extension"
rescue LoadError
  # The Ceradoc model front end needs no Asciidoctor; hosts without it still
  # get the model hook registered above.
  nil
end
