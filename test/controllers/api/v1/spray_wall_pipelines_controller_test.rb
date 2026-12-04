# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class SprayWallPipelinesControllerTest < ActionDispatch::IntegrationTest
      include ActiveJob::TestHelper

      setup do
        @gym = gyms(:my_gym)
        @spray_wall = spray_walls(:my_spray_wall)
        @pipeline = spray_wall_pipelines(:completed_pipeline)
        @admin_headers = api_headers(user: :gym_route_setter_user)
        @no_role_headers = api_headers(user: :lulu)
        @visitor_headers = api_headers(user: :normal_user)
        @public_headers = api_access_token_headers
      end

      def pipelines_url
        api_v1_gym_spray_wall_spray_wall_pipelines_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id)
      end

      test "should get index" do
        get pipelines_url, headers: @admin_headers

        assert_response :success
        data = response.parsed_body["data"]

        assert_equal [ @pipeline.id ], data.pluck("id").map(&:to_i)
        assert_not data.first["attributes"]["running"]
      end

      test "should not get index without session" do
        get pipelines_url, headers: @public_headers

        assert_response :unauthorized
      end

      test "should not get index if not gym administrator" do
        get pipelines_url, headers: @visitor_headers

        assert_response :forbidden
      end

      test "should not get index without manage_opening role" do
        get pipelines_url, headers: @no_role_headers

        assert_response :forbidden
        assert_equal "right_required", response.parsed_body["code_error"]
      end

      test "should show pipeline" do
        get api_v1_gym_spray_wall_spray_wall_pipeline_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: @pipeline.id), headers: @admin_headers

        assert_response :success
        assert_equal "completed", response.parsed_body["data"]["attributes"]["status"]
      end

      test "should create and run pipeline" do
        spray_wall = SprayWall.create!(gym: @gym, picture: { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" })

        assert_difference("SprayWallPipeline.count", 1) do
          assert_enqueued_jobs 1, only: SprayWallPipelineJob do
            post api_v1_gym_spray_wall_spray_wall_pipelines_url(gym_id: @gym.id, spray_wall_id: spray_wall.id),
                 params: { spray_wall_pipeline: { outline_holds_ai_service_id: outline_holds_ai_services(:roboflow_service).id } },
                 headers: @admin_headers,
                 as: :json
          end
        end
        assert_response :success
        attributes = response.parsed_body["data"]["attributes"]

        assert_equal "queuing", attributes["status"]
        assert attributes["running"]
        assert_equal outline_holds_ai_services(:roboflow_service), SprayWallPipeline.last.outline_holds_ai_service
      end

      test "should not create pipeline without outline holds ai service" do
        spray_wall = SprayWall.create!(gym: @gym, picture: { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" })

        assert_no_difference("SprayWallPipeline.count") do
          post api_v1_gym_spray_wall_spray_wall_pipelines_url(gym_id: @gym.id, spray_wall_id: spray_wall.id),
               params: { spray_wall_pipeline: { outline_holds_ai_service_id: nil } },
               headers: @admin_headers,
               as: :json
        end
        assert_response :unprocessable_content
      end

      test "should not create pipeline when spray wall has no picture" do
        assert_no_difference("SprayWallPipeline.count") do
          assert_no_enqueued_jobs only: SprayWallPipelineJob do
            post pipelines_url, headers: @admin_headers, as: :json
          end
        end
        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["base"], "picture_required"
      end

      test "should not create pipeline without manage_opening role" do
        assert_no_difference("SprayWallPipeline.count") do
          post pipelines_url, headers: @no_role_headers, as: :json
        end
        assert_response :forbidden
      end

      test "should not create pipeline with free plan" do
        @gym.update_column(:plan, "free")
        spray_wall = SprayWall.create!(gym: @gym, picture: { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" })

        assert_no_difference("SprayWallPipeline.count") do
          post api_v1_gym_spray_wall_spray_wall_pipelines_url(gym_id: @gym.id, spray_wall_id: spray_wall.id),
               params: { spray_wall_pipeline: { outline_holds_ai_service_id: outline_holds_ai_services(:roboflow_service).id } },
               headers: @admin_headers,
               as: :json
        end
        assert_response :forbidden
        assert_equal "subscribed_plan_required", response.parsed_body["code_error"]
      end

      test "should still get pipelines with free plan" do
        @gym.update_column(:plan, "free")
        get pipelines_url, headers: @admin_headers

        assert_response :success
      end
    end
  end
end
