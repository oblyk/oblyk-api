# frozen_string_literal: true

require "test_helper"

module Api
  module Embedded
    class EmbeddedControllerTest < ActionDispatch::IntegrationTest
      test "should inherit from ApplicationController" do
        assert_operator EmbeddedController, :<, ApplicationController
      end

      test "pagination params that are not single values are a bad request" do
        gym = gyms(:my_gym)
        spray_wall = spray_walls(:my_spray_wall)
        paths = [
          api_embedded_gym_gym_routes_path(gym),
          api_embedded_gym_spray_wall_spray_wall_routes_path(gym, spray_wall)
        ]

        paths.each do |path|
          get "#{path}?page[size]=500"

          assert_response :bad_request
          assert_equal "invalid_parameter", response.parsed_body["code_error"]

          get "#{path}?page=1"

          assert_response :success
        end
      end
    end
  end
end
