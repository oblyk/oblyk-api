# frozen_string_literal: true

Kaminari.configure do |config|
  # Lists give their page size through the `per_page` parameter of the request
  config.max_per_page = 100
end
