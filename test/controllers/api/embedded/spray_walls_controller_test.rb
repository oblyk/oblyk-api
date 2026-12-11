# frozen_string_literal: true

require "test_helper"

module Api
  module Embedded
    class SprayWallsControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @spray_wall = spray_walls(:my_spray_wall)
        @headers = api_access_token_headers
      end

      test "should get show" do
        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @headers, as: :json

        assert_response :success

        json_response = response.parsed_body

        assert_equal @spray_wall.id.to_s, json_response["data"]["id"]
        assert_equal @spray_wall.name, json_response["data"]["attributes"]["name"]
        assert_not_nil json_response["data"]["attributes"]["attachments"]

        included_types = json_response["included"].pluck("type").uniq

        assert_includes included_types, "spray_wall_hold"
        assert_includes included_types, "gym_sector"
      end

      test "should include gym with logo on show" do
        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @headers, as: :json

        assert_response :success

        gym = response.parsed_body["included"].find { |item| item["type"] == "gym" }

        assert_equal @gym.id.to_s, gym["id"]
        assert_equal @gym.name, gym["attributes"]["name"]
        assert gym["attributes"]["attachments"].key?("logo")
        assert_nil gym["relationships"]
      end

      test "should not query gym spaces nor 3D elements on show" do
        queries = []
        callback = ->(*, payload) { queries << payload[:sql] }

        ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
          get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @headers, as: :json
        end

        assert_response :success
        assert_empty(queries.grep(/FROM `gym_spaces`/))
        assert_empty(queries.grep(/FROM `gym_three_d_elements`/))
      end

      test "should not expose admin attributes" do
        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @headers, as: :json

        attributes = response.parsed_body["data"]["attributes"]

        assert_not attributes.key?("admin_app_path")
        assert_not attributes.key?("draft")
        assert_nil attributes["archived_at"]
      end

      test "should return 404 for draft spray wall" do
        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: spray_walls(:draft_spray_wall).id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should get show for archived spray wall" do
        archived_spray_wall = spray_walls(:archived_spray_wall)

        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: archived_spray_wall.id), headers: @headers, as: :json

        assert_response :success

        attributes = response.parsed_body["data"]["attributes"]

        assert_equal archived_spray_wall.id, attributes["id"]
        assert_not_nil attributes["archived_at"]
      end

      test "should return 404 for spray wall of another gym" do
        other_gym = Gym.create!(name: "Autre salle", country: "France", city: "Lyon", big_city: "Lyon", region: "Rhône", address: "1 rue de test", postal_code: "69001", latitude: 45.76, longitude: 4.83, assigned_at: Time.current)

        get api_embedded_gym_spray_wall_url(gym_id: other_gym.id, id: @spray_wall.id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should return 404 for non-existent spray wall" do
        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: 0), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should return 404 if gym has no assigned_at" do
        @gym.update_column(:assigned_at, nil)

        get api_embedded_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @headers, as: :json

        assert_response :not_found
      end

      test "should return 404 for non-existent gym" do
        get api_embedded_gym_spray_wall_url(gym_id: 0, id: @spray_wall.id), headers: @headers, as: :json

        assert_response :not_found
      end
    end
  end
end
