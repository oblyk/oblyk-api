# frozen_string_literal: true

module RateLimitHelper
  # The test environment uses a :null_store, which never counts anything.
  # Counts for real, in memory, `rate_limit` and Rack::Attack requests during the block.
  def with_rate_limit_store(&)
    memory_store = ActiveSupport::Cache::MemoryStore.new
    increment = ->(*args, **options) { memory_store.increment(*args, **options) }

    Rails.cache.stub(:increment, increment, &)
  end
end
