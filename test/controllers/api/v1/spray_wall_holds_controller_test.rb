# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class SprayWallHoldsControllerTest < ActionDispatch::IntegrationTest
      SQUARE = [ [ 0.8, 0.8 ], [ 0.8, 0.9 ], [ 0.9, 0.9 ], [ 0.9, 0.8 ] ].freeze

      setup do
        @gym = gyms(:my_gym)
        @spray_wall = spray_walls(:my_spray_wall)
        @hold = spray_wall_holds(:hold_one)
        @admin_headers = api_headers(user: :gym_route_setter_user)
        @no_role_headers = api_headers(user: :lulu)
        @visitor_headers = api_headers(user: :normal_user)
        @public_headers = api_access_token_headers
      end

      def holds_url
        api_v1_gym_spray_wall_spray_wall_holds_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id)
      end

      def hold_url(hold)
        api_v1_gym_spray_wall_spray_wall_hold_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: hold.id)
      end

      def unused_hold
        SprayWallHold.create!(spray_wall: @spray_wall, points: SQUARE.map(&:dup))
      end

      test "should get index without session" do
        get holds_url, headers: @public_headers

        assert_response :success
        assert_equal spray_wall_holds(:hold_three, :hold_one, :hold_two).map(&:id).to_set,
                     response.parsed_body["data"].pluck("id").to_set(&:to_i)
      end

      test "should show hold without session" do
        get hold_url(@hold), headers: @public_headers

        assert_response :success
        assert_equal @hold.id, response.parsed_body["data"]["id"].to_i
      end

      test "should create hold" do
        assert_difference("@spray_wall.spray_wall_holds.count", 1) do
          post holds_url, params: { spray_wall_hold: { points: SQUARE } }, headers: @admin_headers, as: :json
        end
        assert_response :no_content
        hold = @spray_wall.spray_wall_holds.reorder(:id).last

        assert_in_delta 0.85, hold.cx
        assert_equal "manual", hold.source
      end

      test "should not create invalid hold" do
        assert_no_difference("SprayWallHold.count") do
          post holds_url, params: { spray_wall_hold: { points: [ [ 0.1, 0.1 ], [ 0.2, 0.2 ] ] } }, headers: @admin_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["points"], "must_be_between_3_and_100_points"
      end

      test "should not create hold without points" do
        assert_no_difference("SprayWallHold.count") do
          post holds_url, params: { spray_wall_hold: { active: true } }, headers: @admin_headers, as: :json
        end
        assert_response :unprocessable_content
      end

      test "should not create hold without session" do
        post holds_url, params: { spray_wall_hold: { points: SQUARE } }, headers: @public_headers, as: :json

        assert_response :unauthorized
      end

      test "should not create hold if not gym administrator" do
        post holds_url, params: { spray_wall_hold: { points: SQUARE } }, headers: @visitor_headers, as: :json

        assert_response :forbidden
      end

      test "should not create hold without manage_opening role" do
        post holds_url, params: { spray_wall_hold: { points: SQUARE } }, headers: @no_role_headers, as: :json

        assert_response :forbidden
        assert_equal "right_required", response.parsed_body["code_error"]
      end

      test "should update hold" do
        patch hold_url(@hold), params: { spray_wall_hold: { points: SQUARE } }, headers: @admin_headers, as: :json

        assert_response :no_content
        assert_in_delta 0.85, @hold.reload.cx
      end

      test "should not update hold with invalid points" do
        patch hold_url(@hold), params: { spray_wall_hold: { points: [ [ 0.1, 0.1 ], [ 0.3, 0.3 ], [ 0.3, 0.1 ], [ 0.1, 0.3 ] ] } },
                               headers: @admin_headers, as: :json

        assert_response :unprocessable_content
        assert_in_delta 0.15, @hold.reload.cx
      end

      test "should destroy hold" do
        hold = unused_hold

        assert_difference("SprayWallHold.count", -1) do
          delete hold_url(hold), headers: @admin_headers
        end
        assert_response :no_content
      end

      test "should deactivate instead of destroy hold used by a route" do
        assert_no_difference("SprayWallHold.count") do
          delete hold_url(@hold), headers: @admin_headers
        end
        assert_response :no_content
        assert_not @hold.reload.active
      end

      test "should deactivate hold without changing its points" do
        patch hold_url(@hold), params: { spray_wall_hold: { active: false } }, headers: @admin_headers, as: :json

        assert_response :no_content
        @hold.reload

        assert_not @hold.active
        assert_equal [ [ 0.1, 0.1 ], [ 0.1, 0.2 ], [ 0.2, 0.2 ], [ 0.2, 0.1 ] ], @hold.points
      end

      test "should reactivate hold" do
        @hold.update!(active: false)
        patch hold_url(@hold), params: { spray_wall_hold: { active: true } }, headers: @admin_headers, as: :json

        assert_response :no_content
        assert @hold.reload.active
      end

      test "should update points without changing active" do
        @hold.update!(active: false)
        patch hold_url(@hold), params: { spray_wall_hold: { points: SQUARE } }, headers: @admin_headers, as: :json

        assert_response :no_content
        assert_not @hold.reload.active
        assert_in_delta 0.85, @hold.cx
      end

      test "index exposes active and usage count" do
        @hold.update!(active: false)
        get holds_url, headers: @public_headers

        hold = response.parsed_body["data"].find { |h| h["id"].to_i == @hold.id }["attributes"]

        assert_not hold["active"]
        assert_equal 1, hold["spray_wall_route_holds_count"]
      end

      test "should not destroy hold without manage_opening role" do
        hold = unused_hold

        assert_no_difference("SprayWallHold.count") do
          delete hold_url(hold), headers: @no_role_headers
        end
        assert_response :forbidden
      end

      test "should return not found for hold of another spray wall" do
        delete hold_url(spray_wall_holds(:draft_hold)), headers: @admin_headers

        assert_response :not_found
      end

      # plan souscrit

      test "should not create, update or destroy hold with free plan" do
        @gym.update_column(:plan, "free")
        hold = unused_hold

        assert_no_difference("SprayWallHold.count") do
          post holds_url, params: { spray_wall_hold: { points: SQUARE } }, headers: @admin_headers, as: :json
        end
        assert_response :forbidden
        assert_equal "subscribed_plan_required", response.parsed_body["code_error"]

        patch hold_url(hold), params: { spray_wall_hold: { active: false } }, headers: @admin_headers, as: :json

        assert_response :forbidden
        assert hold.reload.active

        assert_no_difference("SprayWallHold.count") do
          delete hold_url(hold), headers: @admin_headers
        end
        assert_response :forbidden
      end

      test "should still get holds with free plan" do
        @gym.update_column(:plan, "free")
        get holds_url, headers: @public_headers

        assert_response :success
      end
    end
  end
end
