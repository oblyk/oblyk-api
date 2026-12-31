# frozen_string_literal: true

require "test_helper"

class PaginationLimitTest < ActionDispatch::IntegrationTest
  test "lists are limited to 100 items per page" do
    assert_equal 100, Crag.page(1).per(100_000).limit_value
    assert_equal 5, Crag.page(1).per("5").limit_value
  end

  test "searches are limited to 100 items per page" do
    { "100000" => 100, "10" => 10, "0" => 1, "-5" => 1, "" => 25, nil => 25 }.each do |per_page, expected|
      asked = nil
      search = lambda do |_query, **options|
        asked = options[:hits_per_page]
        Kaminari.paginate_array([]).page(1)
      end
      Word.stub(:search, search) do
        get "/api/v1/public/words/search", params: { query: "bloc", per_page: per_page }.compact, headers: api_access_token_headers
      end

      assert_equal expected, asked, per_page.inspect
    end
  end

  test "suggested friends are limited to 100 per page" do
    asked = nil
    proximity = Object.new
    proximity.define_singleton_method(:results) { |per_page:, **| (asked = per_page) && [] }
    ClimberProximity.stub(:new, proximity) do
      get "/api/v1/current_users/suggested_friends", params: { per_page: 100_000 }, headers: api_headers(user: :normal_user)
    end

    assert_equal 100, asked
  end
end
