# frozen_string_literal: true

# Each indexation waits for the Meilisearch server, so it is disabled by default in the tests.
# The tests that really search must do it, as well as their `index!`, inside `with_meilisearch`.
module MeilisearchHelper
  # Without this, a search outside of `with_meilisearch` would silently find nothing
  module SearchGuard
    def ms_raw_search(...)
      raise "Meilisearch is disabled in the tests, use `with_meilisearch { … }`" unless MeiliSearch::Rails.active?

      super
    end
  end

  MeiliSearch::Rails::ClassMethods.prepend(SearchGuard)
  MeiliSearch::Rails.deactivate!

  def with_meilisearch
    MeiliSearch::Rails.activate!
    yield
  ensure
    MeiliSearch::Rails.deactivate!
  end
end
