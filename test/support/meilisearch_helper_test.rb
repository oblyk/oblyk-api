# frozen_string_literal: true

require "test_helper"

class MeilisearchHelperTest < ActiveSupport::TestCase
  test "meilisearch is only active inside with_meilisearch" do
    assert_not_predicate MeiliSearch::Rails, :active?
    with_meilisearch { assert_predicate MeiliSearch::Rails, :active? }

    assert_not_predicate MeiliSearch::Rails, :active?
  end

  test "meilisearch is disabled again after an error" do
    assert_raises(ArgumentError) { with_meilisearch { raise ArgumentError } }

    assert_not_predicate MeiliSearch::Rails, :active?
  end

  test "a search outside of with_meilisearch raises an error" do
    error = assert_raises(RuntimeError) { Word.search("bloc") }

    assert_match "with_meilisearch", error.message
  end
end
