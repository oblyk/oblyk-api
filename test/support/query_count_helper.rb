# frozen_string_literal: true

module QueryCountHelper
  # Checks that a list runs the same number of queries whatever its number of records (no N+1 query).
  # `request` performs the request, the block adds records to the list, with their own associated records.
  # The list needs at least one complete record beforehand, otherwise the first preloading counts as a new query.
  def assert_constant_query_count(request)
    request.call # the first request also loads the organization, the schema…
    before = count_queries(&request)
    yield
    after = count_queries(&request)

    assert_equal before, after, "The number of queries increases with the number of records"
  end

  private

  def count_queries(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    count
  end
end
