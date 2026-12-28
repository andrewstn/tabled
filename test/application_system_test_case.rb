require "test_helper"

# Chrome 159 rejects the wildcard origin in Capybara 3.40's storage reset.
# Fall back to the Selenium driver's cookie and storage cleanup between tests.
if Capybara::VERSION == "3.40.0"
  require "capybara/selenium/driver_specializations/chrome_driver"
  Capybara::Selenium::Driver::ChromeDriver.send(:remove_method, :reset!)
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ]
end
