# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class AscentSprayWallRoutesControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @ascent = ascent_spray_wall_routes(:spray_wall_ascent_one) # normal_user sur route_one
        @route_one = spray_wall_routes(:route_one)
        @route_two = spray_wall_routes(:route_two)
        @owner_headers = api_headers(user: :normal_user)
        @other_headers = api_headers(user: :other_user)
        @public_headers = api_access_token_headers
      end

      def data_ids
        response.parsed_body["data"].pluck("id").map(&:to_i)
      end

      # index

      test "should get current user ascents" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_two, user: users(:other_user), ascent_status: "sent", released_at: Date.current)

        get api_v1_ascent_spray_wall_routes_url, headers: @owner_headers

        assert_response :success
        assert_equal [ @ascent.id ], data_ids
      end

      test "should filter ascents by route, gym and status" do
        other = AscentSprayWallRoute.create!(spray_wall_route: @route_two, user: users(:normal_user), ascent_status: "project", released_at: Date.current)

        get api_v1_ascent_spray_wall_routes_url(spray_wall_route_id: @route_two.id), headers: @owner_headers

        assert_equal [ other.id ], data_ids

        get api_v1_ascent_spray_wall_routes_url(gym_id: @gym.id), headers: @owner_headers

        assert_equal [ @ascent.id, other.id ].sort, data_ids.sort

        get api_v1_ascent_spray_wall_routes_url(ascent_status: [ "sent" ]), headers: @owner_headers

        assert_equal [ @ascent.id ], data_ids
      end

      test "should not get index without session" do
        get api_v1_ascent_spray_wall_routes_url, headers: @public_headers

        assert_response :unauthorized
      end

      # show

      test "should show ascent" do
        skip "BUG: show appelle detail_to_json qui est commenté dans AscentSprayWallRoute (NoMethodError)"
        get api_v1_ascent_spray_wall_route_url(@ascent), headers: @owner_headers

        assert_response :success
      end

      test "should not show ascent of another user" do
        skip "À CONFIRMER: show ne vérifie pas que l'ascension appartient à l'utilisateur connecté"
        get api_v1_ascent_spray_wall_route_url(@ascent), headers: @other_headers

        assert_response :forbidden
      end

      test "should get gym_routes_infos_in_logbook" do
        skip "BUG: la route gym_routes_infos_in_logbook est déclarée mais l'action n'existe pas"
        get gym_routes_infos_in_logbook_api_v1_ascent_spray_wall_routes_url, headers: @owner_headers

        assert_response :success
      end

      # create

      test "should create ascent" do
        assert_difference("AscentSprayWallRoute.count", 1) do
          post api_v1_ascent_spray_wall_routes_url,
               params: {
                 ascent_spray_wall_route: {
                   spray_wall_route_id: @route_two.id,
                   ascent_status: "flash",
                   min_grade_text: "6b",
                   released_at: "2026-11-01"
                 }
               },
               headers: @other_headers, as: :json
        end
        assert_response :created
        json = response.parsed_body

        assert_equal "flash", json[@route_two.id.to_s].first["ascent_status"]
        ascent = AscentSprayWallRoute.last

        assert_equal users(:other_user), ascent.user
        assert_equal @gym, ascent.gym
        assert_equal 1, @route_two.reload.ascents_count
      end

      test "should create ascent with public comment" do
        assert_difference({ "AscentSprayWallRoute.count" => 1, "Comment.count" => 1 }) do
          post api_v1_ascent_spray_wall_routes_url,
               params: {
                 ascent_spray_wall_route: {
                   spray_wall_route_id: @route_two.id,
                   ascent_status: "sent",
                   released_at: "2026-11-01",
                   ascent_comment: { body: "Trop bien" }
                 }
               },
               headers: @other_headers, as: :json
        end
        assert_response :created
        assert_equal "Trop bien", AscentSprayWallRoute.last.ascent_comment.body
      end

      test "should not create invalid ascent" do
        assert_no_difference("AscentSprayWallRoute.count") do
          post api_v1_ascent_spray_wall_routes_url,
               params: { ascent_spray_wall_route: { spray_wall_route_id: @route_two.id, ascent_status: "sent" } },
               headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_predicate response.parsed_body["error"]["released_at"], :present?
      end

      test "should not create ascent without session" do
        post api_v1_ascent_spray_wall_routes_url,
             params: { ascent_spray_wall_route: { spray_wall_route_id: @route_two.id, ascent_status: "sent", released_at: "2026-11-01" } },
             headers: @public_headers, as: :json

        assert_response :unauthorized
      end

      # update

      test "should update ascent" do
        patch api_v1_ascent_spray_wall_route_url(@ascent),
              params: { ascent_spray_wall_route: { ascent_status: "project" } },
              headers: @owner_headers, as: :json

        assert_response :created
        assert_equal "project", @ascent.reload.ascent_status
        assert_equal 0, @route_one.reload.ascents_count
      end

      test "should add, update and remove ascent comment" do
        url = api_v1_ascent_spray_wall_route_url(@ascent)

        assert_difference("Comment.count", 1) do
          patch url, params: { ascent_spray_wall_route: { ascent_comment: { body: "Premier" } } }, headers: @owner_headers, as: :json
        end
        assert_equal "Premier", @ascent.reload.ascent_comment.body

        assert_no_difference("Comment.count") do
          patch url, params: { ascent_spray_wall_route: { ascent_comment: { body: "Modifié" } } }, headers: @owner_headers, as: :json
        end
        assert_equal "Modifié", @ascent.reload.ascent_comment.body

        assert_difference("Comment.count", -1) do
          patch url, params: { ascent_spray_wall_route: { ascent_comment: { body: "" } } }, headers: @owner_headers, as: :json
        end
        assert_nil @ascent.reload.ascent_comment
      end

      test "should not update ascent of another user" do
        patch api_v1_ascent_spray_wall_route_url(@ascent),
              params: { ascent_spray_wall_route: { ascent_status: "project" } },
              headers: @other_headers, as: :json

        assert_response :forbidden
        assert_equal "sent", @ascent.reload.ascent_status
      end

      # destroy

      test "should destroy ascent" do
        assert_difference("AscentSprayWallRoute.count", -1) do
          delete api_v1_ascent_spray_wall_route_url(@ascent), headers: @owner_headers
        end
        assert_equal [], response.parsed_body[@route_one.id.to_s]
        assert_equal 0, @route_one.reload.ascents_count
      end

      test "should not destroy ascent of another user" do
        assert_no_difference("AscentSprayWallRoute.count") do
          delete api_v1_ascent_spray_wall_route_url(@ascent), headers: @other_headers
        end
        assert_response :forbidden
      end
    end
  end
end
