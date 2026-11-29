# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class GymLevelsControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @user = users(:gym_route_setter_user)
        @user_headers = api_headers(user: :gym_route_setter_user)
        @gym_level = gym_levels(:one)
      end

      test "should get index" do
        get api_v1_gym_gym_levels_url(gym_id: @gym.id), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_instance_of Array, json_response
      end

      test "should get index with average_for_sector_id" do
        sector = gym_sectors(:my_gym_sector)
        get api_v1_gym_gym_levels_url(gym_id: @gym.id, average_for_sector_id: sector.id), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_instance_of Array, json_response

        bouldering_level = json_response.find { |l| l["climbing_type"] == "bouldering" }

        assert_predicate bouldering_level, :present?

        level_with_average = bouldering_level["levels"].find { |l| l["order"] == 1 }

        assert_in_delta(34.0, level_with_average["average_grade"].to_f)
      end

      test "should update all gym levels" do
        put update_all_api_v1_gym_gym_levels_url(gym_id: @gym.id),
            params: {
              gym_levels: {
                bouldering: {
                  enabled: true,
                  grade_system: "french",
                  levels: [
                    { order: 1, color: "#ff0000", default_grade: "5a", default_point: 150 }
                  ]
                },
                sport_climbing: {
                  enabled: false
                },
                pan: {
                  enabled: false
                }
              }
            },
            headers: @user_headers, as: :json

        assert_response :no_content
        @gym_level.reload

        assert_equal "5a", @gym_level.levels.first["default_grade"]
        assert_equal 150, @gym_level.levels.first["default_point"]
      end

      test "should fail to update_all if not authorized" do
        other_user_headers = api_headers(user: :lulu)
        put update_all_api_v1_gym_gym_levels_url(gym_id: @gym.id),
            params: {
              gym_levels: {
                bouldering: { enabled: true },
                sport_climbing: { enabled: true },
                pan: { enabled: true }
              }
            },
            headers: other_user_headers, as: :json

        assert_response :no_content
      end

      test "should update spray wall gym level" do
        put update_all_api_v1_gym_gym_levels_url(gym_id: @gym.id),
            params: {
              gym_levels: {
                spray_wall: {
                  enabled: true,
                  level_representation: "tag",
                  sub_level_enabled: true,
                  sub_level_max: 3,
                  levels: [
                    { order: 1, color: "#123456", default_grade: "6c", default_point: 450 },
                    { order: 2, color: "#654321", default_grade: "7a", default_point: 500 }
                  ]
                }
              }
            },
            headers: @user_headers, as: :json

        assert_response :no_content
        spray_wall_level = gym_levels(:four).reload

        assert_equal 2, spray_wall_level.levels.size
        assert_equal "#123456", spray_wall_level.levels.first["color"]
        assert spray_wall_level.sub_level_enabled
        assert_equal 3, spray_wall_level.sub_level_max
      end

      test "should ignore climbing types missing from update_all payload" do
        put update_all_api_v1_gym_gym_levels_url(gym_id: @gym.id),
            params: { gym_levels: { spray_wall: { enabled: false } } },
            headers: @user_headers, as: :json

        assert_response :no_content
        assert_not gym_levels(:four).reload.enabled
        assert_equal "4a", @gym_level.reload.levels.first["default_grade"]
      end

      test "should ignore climbing type without gym level on update_all" do
        gym_levels(:four).destroy

        put update_all_api_v1_gym_gym_levels_url(gym_id: @gym.id),
            params: { gym_levels: { spray_wall: { enabled: false } } },
            headers: @user_headers, as: :json

        assert_response :no_content
      end
    end
  end
end
