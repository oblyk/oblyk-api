# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

class QueryCountHelperTest < ActiveSupport::TestCase
  include QueryCountHelper

  setup do
    @add_words = lambda do
      Word.create!(name: "Arquée", definition: "Une prise", user: users(:normal_user))
      Word.create!(name: "Bac", definition: "Une prise", user: users(:other_user))
    end
    words(:with_fingers).update!(user: users(:super_admin_user))
  end

  test "accepts a list with preloaded associations" do
    assert_constant_query_count(-> { Word.includes(:user).map { |word| word.user&.uuid } }, &@add_words)
  end

  test "reports a query per record" do
    assert_raises(Minitest::Assertion) do
      assert_constant_query_count(-> { Word.all.map { |word| word.user&.uuid } }, &@add_words)
    end
  end
end
