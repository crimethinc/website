require 'capybara/rspec'
require 'capybara/cuprite'

Capybara.register_driver(:cuprite) do |app|
  Capybara::Cuprite::Driver.new(
    app,
    process_timeout: Integer(ENV.fetch('CUPRITE_PROCESS_TIMEOUT', 15)), # startup ceiling (default was 10)
    timeout:         Integer(ENV.fetch('CUPRITE_TIMEOUT', 10))          # CDP command ceiling (default 5)
  )
end

Capybara.javascript_driver = :cuprite

RSpec.configure do |config|
  config.before(:each, type: :system) do
    if self.class.metadata[:js]
      driven_by :cuprite
    else
      driven_by :rack_test
    end
  end
end
