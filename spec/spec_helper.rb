require "metanorma/plugin/etassia"
require "metanorma/plugin/etassia/model/document"
require "metanorma/plugin/etassia/model/source"
require "fileutils"
Dir[File.join(__dir__, "support", "*.rb")].each { |f| require f }

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
end
