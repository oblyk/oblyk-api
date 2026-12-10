# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class SprayWallsControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @spray_wall = spray_walls(:my_spray_wall)
        @draft_spray_wall = spray_walls(:draft_spray_wall)
        @admin_headers = api_headers(user: :gym_route_setter_user) # rôle manage_opening
        @no_role_headers = api_headers(user: :lulu) # administrateur sans manage_opening
        @visitor_headers = api_headers(user: :normal_user) # pas administrateur
        @public_headers = api_access_token_headers
      end

      def picture_upload
        fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg")
      end

      def multipart_headers
        @admin_headers.except("Content-Type")
      end

      def data_ids
        response.parsed_body["data"].pluck("id").map(&:to_i)
      end

      # index & show (public)

      test "should get index without session" do
        get api_v1_gym_spray_walls_url(gym_id: @gym.id), headers: @public_headers

        assert_response :success
        assert_equal spray_walls(:my_spray_wall, :draft_spray_wall, :archived_spray_wall).map(&:id).sort, data_ids.sort
      end

      test "should get index of active spray walls only" do
        get api_v1_gym_spray_walls_url(gym_id: @gym.id, active: "true"), headers: @public_headers

        assert_response :success
        assert_equal [ @spray_wall.id ], data_ids
      end

      test "should show spray wall with holds without session" do
        get api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @public_headers

        assert_response :success
        json = response.parsed_body

        assert_equal @spray_wall.id, json["data"]["id"].to_i
        assert_equal "Spray wall du fond", json["data"]["attributes"]["name"]
        assert_equal 3, json["included"].count { |item| item["type"] == "spray_wall_hold" }
      end

      test "should return not found for unknown spray wall" do
        get api_v1_gym_spray_wall_url(gym_id: @gym.id, id: 0), headers: @public_headers

        assert_response :not_found
      end

      # create

      test "should create spray wall" do
        assert_difference("SprayWall.count", 1) do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id),
               params: { spray_wall: { name: "Nouveau spray", gym_sector_id: gym_sectors(:my_gym_sector).id, picture: picture_upload } },
               headers: multipart_headers
        end
        assert_response :success
        json = response.parsed_body["data"]["attributes"]

        assert_equal "Nouveau spray", json["name"]
        assert_equal 4, json["number"]
        assert json["draft"]
      end

      test "should create spray wall with picture and store its dimensions" do
        post api_v1_gym_spray_walls_url(gym_id: @gym.id),
             params: { spray_wall: { name: "Avec photo", picture: picture_upload } },
             headers: multipart_headers

        assert_response :success
        spray_wall = SprayWall.find(response.parsed_body["data"]["id"])

        assert_predicate spray_wall.picture, :attached?
        assert_predicate spray_wall.picture_width, :positive?
        assert_predicate spray_wall.picture_height, :positive?
      end

      test "should ignore gym_space_id when creating spray wall" do
        post api_v1_gym_spray_walls_url(gym_id: @gym.id),
             params: { spray_wall: { name: "Nouveau spray", gym_space_id: gym_spaces(:my_gym_boulder_space).id, picture: picture_upload } },
             headers: multipart_headers

        assert_response :success
      end

      test "should not create spray wall without picture" do
        assert_no_difference("SprayWall.count") do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id),
               params: { spray_wall: { name: "Sans photo" } },
               headers: @admin_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["picture"], "is_mandatory"
      end

      test "should not archive spray wall without manage_opening role" do
        put archived_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @no_role_headers

        assert_response :forbidden
        assert_not @spray_wall.reload.archived?
      end

      test "should not create spray wall without session" do
        assert_no_difference("SprayWall.count") do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id), params: { spray_wall: { name: "X" } }, headers: @public_headers, as: :json
        end
        assert_response :unauthorized
      end

      test "should not create spray wall if not gym administrator" do
        assert_no_difference("SprayWall.count") do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id), params: { spray_wall: { name: "X" } }, headers: @visitor_headers, as: :json
        end
        assert_response :forbidden
        assert_equal "not_allowed", response.parsed_body["code_error"]
      end

      test "should not create spray wall without manage_opening role" do
        assert_no_difference("SprayWall.count") do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id), params: { spray_wall: { name: "X" } }, headers: @no_role_headers, as: :json
        end
        assert_response :forbidden
        assert_equal "right_required", response.parsed_body["code_error"]
      end

      # update & destroy

      test "should update spray wall" do
        patch api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id),
              params: { spray_wall: { name: "Nouveau nom" } },
              headers: @admin_headers, as: :json

        assert_response :success
        assert_equal "Nouveau nom", @spray_wall.reload.name
      end

      test "should not update spray wall without manage_opening role" do
        patch api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id),
              params: { spray_wall: { name: "Nouveau nom" } },
              headers: @no_role_headers, as: :json

        assert_response :forbidden
        assert_equal "Spray wall du fond", @spray_wall.reload.name
      end

      test "should destroy spray wall" do
        assert_difference("SprayWall.count", -1) do
          delete api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @draft_spray_wall.id), headers: @admin_headers
        end
        assert_response :no_content
      end

      test "should not destroy spray wall if not gym administrator" do
        assert_no_difference("SprayWall.count") do
          delete api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @draft_spray_wall.id), headers: @visitor_headers
        end
        assert_response :forbidden
      end

      # picture

      test "should add picture and store its dimensions" do
        spray_wall = spray_walls(:archived_spray_wall) # sans prise
        post add_picture_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: spray_wall.id),
             params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
             headers: @admin_headers.except("Content-Type")

        assert_response :no_content
        spray_wall.reload

        assert_predicate spray_wall.picture, :attached?
        assert_predicate spray_wall.picture_width, :positive?
        assert_predicate spray_wall.picture_height, :positive?
      end

      test "should not add picture when spray wall has holds" do
        post add_picture_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id),
             params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
             headers: @admin_headers.except("Content-Type")

        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["picture"], "locked_by_holds"
        assert_not @spray_wall.reload.picture.attached?
        assert_equal 1000, @spray_wall.picture_width
      end

      test "should not change picture with update when spray wall has holds" do
        patch api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id),
              params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
              headers: @admin_headers.except("Content-Type")

        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["picture"], "locked_by_holds"
      end

      test "should change picture with update and store its dimensions when spray wall has no holds" do
        spray_wall = spray_walls(:archived_spray_wall)
        patch api_v1_gym_spray_wall_url(gym_id: @gym.id, id: spray_wall.id),
              params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
              headers: @admin_headers.except("Content-Type")

        assert_response :success
        assert_predicate spray_wall.reload.picture_width, :positive?
      end

      test "should not add picture with wrong format" do
        post add_picture_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id),
             params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/participants.csv", "text/csv") } },
             headers: @admin_headers.except("Content-Type")

        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["base"], "file_wrong_format"
      end

      test "should not add picture without manage_opening role" do
        spray_wall = spray_walls(:archived_spray_wall)
        post add_picture_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: spray_wall.id),
             params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
             headers: @no_role_headers.except("Content-Type")

        assert_response :forbidden
        assert_not spray_wall.reload.picture.attached?
      end

      # publish / archive

      test "should publish spray wall" do
        freeze_time do
          put publish_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @draft_spray_wall.id), headers: @admin_headers

          assert_response :no_content
          @draft_spray_wall.reload

          assert_not @draft_spray_wall.draft
          assert_equal Time.current, @draft_spray_wall.opened_at
        end
      end

      test "should unpublish spray wall" do
        put unpublish_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @admin_headers

        assert_response :no_content
        assert @spray_wall.reload.draft
      end

      test "should not publish spray wall without manage_opening role" do
        put publish_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @draft_spray_wall.id), headers: @no_role_headers

        assert_response :forbidden
        assert @draft_spray_wall.reload.draft
      end

      test "should archive spray wall" do
        put archived_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @admin_headers

        assert_response :no_content
        assert_predicate @spray_wall.reload, :archived?
      end

      test "should unarchive spray wall" do
        archived = spray_walls(:archived_spray_wall)
        put unarchived_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: archived.id), headers: @admin_headers

        assert_response :no_content
        assert_not archived.reload.archived?
      end

      # plan souscrit

      test "should create spray wall with free trial plan" do
        @gym.update_column(:plan, "free_trial")

        assert_difference("SprayWall.count", 1) do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id), params: { spray_wall: { name: "Essai", picture: picture_upload } }, headers: multipart_headers
        end
        assert_response :success
      end

      test "should not create spray wall with free plan" do
        @gym.update_column(:plan, "free")

        assert_no_difference("SprayWall.count") do
          post api_v1_gym_spray_walls_url(gym_id: @gym.id), params: { spray_wall: { name: "Gratuit" } }, headers: @admin_headers, as: :json
        end
        assert_response :forbidden
        assert_equal "subscribed_plan_required", response.parsed_body["code_error"]
      end

      test "should still add picture with free plan" do
        @gym.update_column(:plan, "free")
        spray_wall = spray_walls(:archived_spray_wall) # sans prise
        post add_picture_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: spray_wall.id),
             params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
             headers: @admin_headers.except("Content-Type")

        assert_response :no_content
        assert_predicate spray_wall.reload.picture, :attached?
      end

      test "should still change picture with update with free plan" do
        @gym.update_column(:plan, "free")
        spray_wall = spray_walls(:archived_spray_wall)
        patch api_v1_gym_spray_wall_url(gym_id: @gym.id, id: spray_wall.id),
              params: { spray_wall: { picture: fixture_file_upload("test/fixtures/files/image.jpg", "image/jpeg") } },
              headers: @admin_headers.except("Content-Type")

        assert_response :success
        assert_predicate spray_wall.reload.picture, :attached?
      end

      test "should still update, publish, unpublish, archive and unarchive spray wall with free plan" do
        @gym.update_column(:plan, "free")

        patch api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), params: { spray_wall: { name: "Renommé" } }, headers: @admin_headers, as: :json

        assert_response :success
        assert_equal "Renommé", @spray_wall.reload.name

        put unpublish_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @admin_headers

        assert_response :no_content
        put publish_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @admin_headers

        assert_response :no_content
        put archived_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @admin_headers

        assert_response :no_content
        put unarchived_api_v1_gym_spray_wall_url(gym_id: @gym.id, id: @spray_wall.id), headers: @admin_headers

        assert_response :no_content
      end
    end
  end
end
