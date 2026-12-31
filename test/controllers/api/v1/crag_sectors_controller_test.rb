# frozen_string_literal: true

require "test_helper"
require "support/open_meteo_helper"

module Api
  module V1
    class CragSectorsControllerTest < ActionDispatch::IntegrationTest
      include OpenMeteoHelper

      setup do
        @crag = crags(:rocher_des_aures)
        @crag_sector = crag_sectors(:sector_one)
        @user_headers = api_headers(user: :normal_user)
        @admin_headers = api_headers(user: :super_admin_user)
      end

      test "should get index" do
        get api_v1_crag_crag_sectors_url(@crag), headers: @user_headers

        assert_response :success
      end

      test "should show crag_sector" do
        get api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get versions" do
        get versions_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get photos" do
        get photos_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get videos" do
        get videos_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get route_figures" do
        get route_figures_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get weather, falling back on the crag faces and elevation" do
        travel_to Time.utc(2026, 6, 15, 10)
        params = nil
        execute = lambda do |**options|
          params = options[:headers][:params]
          OpenMeteoHelper::FakeResponse.new(200, open_meteo_response(dates: Date.new(2026, 6, 13)..Date.new(2026, 6, 18)).to_json)
        end

        stub_open_meteo(execute) do
          get weather_api_v1_crag_sector_url(@crag_sector), headers: @user_headers
        end

        assert_response :success
        assert_equal [ 44.469592, 5.058089, 713.0 ], params.values_at(:latitude, :longitude, :elevation)

        json = response.parsed_body

        assert_equal "protected", json["rain"] # the crag is exposed
        assert_equal(%w[south_east], json["faces"].pluck("orientation"))
        assert_equal "south_east", json["best"]["orientation"]
        assert_equal "good", json["best"]["level"]
        assert_not_empty json["best"]["days"]
      end

      test "should get weather with the sector own faces, rain and sun inherited from the crag" do
        travel_to Time.utc(2026, 6, 15, 10)
        sector = crag_sectors(:sector_two)
        sector.update_columns(north: true, west: true)

        stub_open_meteo(open_meteo_response(dates: Date.new(2026, 6, 13)..Date.new(2026, 6, 18))) do
          get weather_api_v1_crag_sector_url(sector), headers: @user_headers
        end

        assert_response :success
        json = response.parsed_body

        assert_equal %w[exposed sunny_all_day], json.values_at("rain", "sun")
        assert_equal(%w[north west], json["faces"].pluck("orientation"))
      end

      test "should get a neutral weather score when neither the sector nor the crag has a face" do
        travel_to Time.utc(2026, 6, 15, 10)
        @crag.update_columns(south_east: false)

        stub_open_meteo(open_meteo_response(dates: Date.new(2026, 6, 13)..Date.new(2026, 6, 18))) do
          get weather_api_v1_crag_sector_url(@crag_sector), headers: @user_headers
        end

        assert_response :success
        json = response.parsed_body

        assert_empty json["faces"]
        assert_nil json["best"]["orientation"]
        assert_equal "good", json["best"]["level"]
      end

      test "should get a null weather score when no slot can be scored" do
        travel_to Time.utc(2026, 6, 15, 10)

        # Forecast entirely in the past
        stub_open_meteo(open_meteo_response(dates: Date.new(2026, 6, 10)..Date.new(2026, 6, 12))) do
          get weather_api_v1_crag_sector_url(@crag_sector), headers: @user_headers
        end

        assert_response :success
        best = response.parsed_body["best"]

        assert_equal "south_east", best["orientation"]
        assert_nil best["score"]
        assert_nil best["level"]
        assert_nil best["next_good_window"]
        assert_empty best["days"]
      end

      test "should answer 503 when weather is unavailable" do
        stub_open_meteo(->(**_options) { OpenMeteoHelper::FakeResponse.new(500, "") }) do
          get weather_api_v1_crag_sector_url(@crag_sector), headers: @user_headers
        end

        assert_response :service_unavailable
        assert_equal({ "error" => "weather_unavailable" }, response.parsed_body)
      end

      test "should get geo_json_around" do
        get geo_json_around_api_v1_crag_crag_sectors_url(@crag), headers: @user_headers

        assert_response :success
      end

      test "should get geo_json_around with exclusion" do
        get geo_json_around_api_v1_crag_crag_sectors_url(@crag), params: { exclude_id: @crag_sector.id }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body
        features = json_response["features"]
        features.each do |feature|
          assert_not_equal @crag_sector.id, feature["properties"]["id"] if feature["properties"]["type"] == "CragSector"
        end
      end

      test "should create crag_sector" do
        assert_difference("CragSector.count") do
          post api_v1_crag_crag_sectors_url(@crag),
               params: {
                 crag_sector: {
                   name: "New Sector",
                   latitude: 44.5,
                   longitude: 5.1
                 }
               },
               headers: @user_headers,
               as: :json
        end
        assert_response :success
      end

      test "should not create crag_sector with invalid params" do
        post api_v1_crag_crag_sectors_url(@crag),
             params: {
               crag_sector: {
                 name: ""
               }
             },
             headers: @user_headers,
             as: :json

        assert_response :unprocessable_content
      end

      test "should update crag_sector" do
        put api_v1_crag_crag_sector_url(@crag, @crag_sector),
            params: { crag_sector: { name: "Updated Sector Name" } },
            headers: @user_headers,
            as: :json

        assert_response :success
        @crag_sector.reload

        assert_equal "Updated Sector Name", @crag_sector.name
      end

      test "should not update crag_sector with invalid params" do
        put api_v1_crag_crag_sector_url(@crag, @crag_sector),
            params: { crag_sector: { name: "" } },
            headers: @user_headers,
            as: :json

        assert_response :unprocessable_content
      end

      test "should destroy crag_sector" do
        assert_difference("CragSector.count", -1) do
          delete api_v1_crag_sector_url(@crag_sector), headers: @admin_headers, as: :json
        end
        assert_response :success
      end

      test "should not destroy crag_sector if not super_admin" do
        assert_no_difference("CragSector.count") do
          delete api_v1_crag_sector_url(@crag_sector), headers: @user_headers, as: :json
        end
        assert_response :forbidden
      end

      test "should not create crag_sector if not logged in" do
        assert_no_difference("CragSector.count") do
          post api_v1_crag_crag_sectors_url(@crag),
               params: {
                 crag_sector: {
                   name: "New Sector"
                 }
               },
               headers: api_access_token_headers,
               as: :json
        end
        assert_response :unauthorized
      end

      test "should not update crag_sector if not logged in" do
        put api_v1_crag_crag_sector_url(@crag, @crag_sector),
            params: { crag_sector: { name: "Updated Sector Name" } },
            headers: api_access_token_headers,
            as: :json

        assert_response :unauthorized
      end
    end
  end
end
