# frozen_string_literal: true

require "test_helper"

module Api
  module Embedded
    class SprayWallRoutesControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @spray_wall = spray_walls(:my_spray_wall)
        @route_one = spray_wall_routes(:route_one)
        @route_two = spray_wall_routes(:route_two)
        @headers = api_access_token_headers
      end

      def index_url(**params)
        api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, **params)
      end

      def get_index(filters:)
        get index_url, params: { filters: filters.map(&:to_json) }, headers: @headers
      end

      def response_ids
        response.parsed_body["data"].pluck("id").map(&:to_i)
      end

      test "should get index" do
        get index_url, headers: @headers, as: :json

        assert_response :success
        assert_equal [ @route_one.id, @route_two.id ].sort, response_ids.sort
        assert_includes response.parsed_body["included"].pluck("type"), "spray_wall_route_hold"
      end

      test "should not expose user specific data on index" do
        get index_url, headers: @headers, as: :json

        route = response.parsed_body["data"].first

        assert_not route["attributes"].key?("current_user")
        assert_not route["relationships"].key?("my_ascents")
      end

      test "should not include users and videos on index" do
        get index_url, headers: @headers, as: :json

        included_types = response.parsed_body["included"].pluck("type").uniq

        assert_not_includes included_types, "user"
        assert_not_includes included_types, "video"
      end

      test "should count inactive holds on index" do
        spray_wall_holds(:hold_one).update_column(:active, false)

        get index_url, headers: @headers, as: :json

        routes = response.parsed_body["data"].index_by { |data| data["id"].to_i }

        assert_equal 1, routes[@route_one.id]["attributes"]["inactive_holds_count"]
        assert_equal 0, routes[@route_two.id]["attributes"]["inactive_holds_count"]
      end

      test "should expose author name" do
        get index_url, headers: @headers, as: :json

        route = response.parsed_body["data"].find { |data| data["id"] == @route_one.id.to_s }

        assert_equal @route_one.user.full_name, route["attributes"]["user_name"]
      end

      test "should order index by difficulty" do
        get index_url(order_by: "difficulty", direction: "desc"), headers: @headers, as: :json

        assert_response :success
        assert_equal [ @route_two.id, @route_one.id ], response_ids
      end

      test "should order index by ascents_count" do
        get index_url(order_by: "ascents_count", direction: "asc"), headers: @headers, as: :json

        assert_response :success
        assert_equal [ @route_two.id, @route_one.id ], response_ids
      end

      test "should order index by id when values are equal" do
        get index_url(order_by: "likes_count", direction: "desc"), headers: @headers, as: :json

        assert_response :success
        assert_equal [ @route_one.id, @route_two.id ].sort, response_ids
      end

      test "should order index by id without order_by" do
        get index_url, headers: @headers, as: :json

        assert_response :success
        assert_equal [ @route_one.id, @route_two.id ].sort, response_ids
      end

      test "should accept every order_by" do
        %w[opened_at difficulty ascents_count likes_count comments_count unknown].each do |order_by|
          get index_url(order_by: order_by), headers: @headers, as: :json

          assert_response :success
          assert_equal 2, response_ids.size, order_by
        end
      end

      test "should filter index by style" do
        get_index(filters: [ { type: "style", value: "dynamic" } ])

        assert_response :success
        assert_equal [ @route_two.id ], response_ids
      end

      test "should ignore unknown style filter" do
        get_index(filters: [ { type: "style", value: "not_a_style" } ])

        assert_response :success
        assert_equal [ @route_one.id, @route_two.id ].sort, response_ids.sort
      end

      test "should filter index by user" do
        get_index(filters: [ { type: "user", value: users(:normal_user).id } ])

        assert_response :success
        assert_equal [ @route_one.id ], response_ids
      end

      test "should filter index by spray wall route variants" do
        @route_two.update_column(:spray_wall_route_parent_id, @route_one.id)

        get_index(filters: [ { type: "spray_wall_route_variants", value: @route_one.id } ])

        assert_response :success
        assert_equal [ @route_two.id ], response_ids
      end

      test "should hide spray wall route variants" do
        @route_two.update_column(:spray_wall_route_parent_id, @route_one.id)

        get_index(filters: [ { type: "hide_spray_wall_route_variants", value: true } ])

        assert_response :success
        assert_equal [ @route_one.id ], response_ids
      end

      test "should filter index by spray wall hold" do
        get_index(filters: [ { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id } ])

        assert_response :success
        assert_equal [ @route_two.id ], response_ids
      end

      test "should combine filters" do
        get_index(
          filters: [
            { type: "user", value: users(:normal_user).id },
            { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id }
          ]
        )

        assert_response :success
        assert_empty response_ids
      end

      test "should not fail on non scalar filter values" do
        get_index(filters: [ { type: "user", value: [ users(:normal_user).id ] }, { type: "spray_wall_hold", value: { id: 1 } } ])

        assert_response :success
        assert_empty response_ids
      end

      test "should ignore malformed filters" do
        get index_url, params: { filters: [ "not json", [ 1, 2 ].to_json ] }, headers: @headers

        assert_response :success
        assert_equal [ @route_one.id, @route_two.id ].sort, response_ids.sort
      end

      test "should filter index with Rails notation" do
        @route_two.update_column(:spray_wall_route_parent_id, @route_one.id)

        {
          { type: "style", value: "dynamic" } => @route_two,
          { type: "user", value: users(:normal_user).id } => @route_one,
          { type: "spray_wall_route_variants", value: @route_one.id } => @route_two,
          { type: "hide_spray_wall_route_variants", value: true } => @route_one,
          { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id } => @route_two
        }.each do |filter, expected_route|
          get index_url, params: { filters: { "0" => filter } }, headers: @headers

          assert_response :success
          assert_equal [ expected_route.id ], response_ids, filter[:type]
        end
      end

      test "should combine filters with Rails notation" do
        filters = {
          "0" => { type: "user", value: users(:normal_user).id },
          "1" => { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id }
        }
        get index_url, params: { filters: filters }, headers: @headers

        assert_response :success
        assert_empty response_ids
      end

      test "should not fail on malformed filters with Rails notation" do
        [ { foo: "bar" }, { "0" => { type: "unknown", value: "1" } }, { "0" => { value: { id: 1 } } } ].each do |filters|
          get index_url, params: { filters: filters }, headers: @headers

          assert_response :success
          assert_equal 2, response_ids.size
        end
      end

      test "should return 404 on index for draft spray wall" do
        get api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: spray_walls(:draft_spray_wall).id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should get index for archived spray wall" do
        get api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: spray_walls(:archived_spray_wall).id), headers: @headers, as: :json

        assert_response :success
        assert_empty response_ids
      end

      test "should return 404 on index if gym has no assigned_at" do
        @gym.update_column(:assigned_at, nil)

        get index_url, headers: @headers, as: :json

        assert_response :not_found
      end

      test "should return 404 on show if gym has no assigned_at" do
        @gym.update_column(:assigned_at, nil)

        get api_embedded_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: @route_one.id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should return 404 on available filters if gym has no assigned_at" do
        @gym.update_column(:assigned_at, nil)

        get available_filters_api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should return 404 on index for non-existent gym" do
        get api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: 0, spray_wall_id: @spray_wall.id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should get available filters" do
        get available_filters_api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id), headers: @headers, as: :json

        assert_response :success

        json_response = response.parsed_body

        assert_equal({ "finger" => 1, "technical" => 1, "dynamic" => 1 }, json_response["styles"])
        assert_equal [ users(:normal_user).id, users(:other_user).id ].sort, json_response["climbers"].pluck("id").sort
        assert(json_response["climbers"].none? { |climber| climber.key?("friend") })
        assert(json_response["climbers"].all? { |climber| climber["attachments"].key?("avatar") })
      end

      test "available filters sort climbers by routes count" do
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user))

        get available_filters_api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id), headers: @headers, as: :json

        assert_response :success

        climbers = response.parsed_body["climbers"]

        assert_equal [ users(:other_user).id, users(:normal_user).id ], climbers.pluck("id")
        assert_equal 2, climbers.first["spray_wall_routes_count"]
      end

      test "should return 404 on available filters for draft spray wall" do
        get available_filters_api_embedded_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: spray_walls(:draft_spray_wall).id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should get show" do
        get api_embedded_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: @route_one.id), headers: @headers, as: :json

        assert_response :success

        json_response = response.parsed_body

        assert_equal @route_one.id.to_s, json_response["data"]["id"]
        assert_equal @route_one.name, json_response["data"]["attributes"]["name"]

        included_types = json_response["included"].pluck("type").uniq

        assert_includes included_types, "spray_wall_route_hold"
        assert_includes included_types, "spray_wall_hold"
      end

      test "should include author with avatar on show" do
        get api_embedded_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: @route_one.id), headers: @headers, as: :json

        assert_response :success

        user = response.parsed_body["included"].find { |item| item["type"] == "user" }

        assert_equal @route_one.user_id.to_s, user["id"]
        assert_equal @route_one.user.full_name, user["attributes"]["full_name"]
        assert user["attributes"]["attachments"].key?("avatar")
        assert_not user["attributes"].key?("uuid")
        assert_not user["attributes"].key?("email")
      end

      test "should include videos on show" do
        get api_embedded_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: @route_one.id), headers: @headers, as: :json

        assert_response :success

        video_ids = response.parsed_body["included"].select { |item| item["type"] == "video" }.pluck("id")

        assert_equal [ videos(:video_spray_wall_route).id.to_s ], video_ids
      end

      test "should return 404 for non-existent spray wall route" do
        get api_embedded_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: 0), headers: @headers, as: :json

        assert_response :not_found
      end
    end
  end
end
