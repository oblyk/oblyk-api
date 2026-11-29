# frozen_string_literal: true

require "test_helper"

class FootAuthorizationTest < ActiveSupport::TestCase
  test "LIST contains all foot authorizations" do
    assert_equal %w[free_cachou foot_imposed no_foot free_foot], FootAuthorization::LIST
  end

  test "LIST is frozen" do
    assert_predicate FootAuthorization::LIST, :frozen?
  end
end
