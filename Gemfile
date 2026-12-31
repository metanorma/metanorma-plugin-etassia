source "https://rubygems.org"

gemspec

# Etassia 0.1.2 is the first release on lutaml 0.12 (the pre-0.1.2 line
# carried lutaml-model 0.8, which conflicts with the stack's lutaml 0.12).
# The not-applicable table in spec/plantuml_corpus_spec.rb matches this
# release; bump both together.
gem "etassia", "~> 0.1.2"

# The flavour smoke spec (spec/plantuml_flavor_standoc_spec.rb) converts through a
# real Metanorma flavour; the model front end comes from the mxg branch.
gem "metanorma", github: "metanorma/metanorma", branch: "feat/mxg-stack"
