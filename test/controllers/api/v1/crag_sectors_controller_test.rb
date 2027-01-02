# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class CragSectorsControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @crag = crags(:rocher_des_aures)
        @crag_sector = crag_sectors(:sector_one)
        @user_headers = api_headers(user: :normal_user)
        @admin_headers = api_headers(user: :super_admin_user)
      end

      test "should get index" do
        get api_v1_crag_crag_sectors_url(@crag), headers: @user_headers

        assert_response :success
        data = response.parsed_body["data"]

        assert_equal @crag.crag_sectors.order(:name).ids, data.map { |sector| sector["id"].to_i }
        assert data.first["attributes"].key?("photo")
        assert_not data.first["attributes"].key?("photo_count")
      end

      test "index should run the same number of queries whatever the number of sectors" do
        request = -> { get api_v1_crag_crag_sectors_url(@crag), headers: @user_headers }

        assert_constant_query_count(request) do
          3.times { |index| CragSector.create!(name: "Sector #{index}", crag: @crag, latitude: 44.4, longitude: 5) }
        end
      end

      test "should show crag_sector" do
        { @user_headers => 1, api_access_token_headers => 0 }.each do |headers, level|
          get api_v1_crag_sector_url(@crag_sector), headers: headers

          assert_response :success
          attributes = response.parsed_body["data"]["attributes"]
          crag = response.parsed_body["included"].find { |item| item["type"] == "crag" }["attributes"]

          assert(%w[versions_count photo_count history photo].all? { |key| attributes.key?(key) })
          assert_equal %w[cover static_map static_map_banner], crag["attachments"].keys.sort
          assert_equal level, crag["current_user"]["grade_protection"]["level"]
        end
      end

      test "sector of a deleted crag should not be found" do
        @crag.destroy

        [ api_v1_crag_sector_url(@crag_sector), photos_api_v1_crag_sector_url(@crag_sector) ].each do |url|
          get url, headers: @user_headers

          assert_response :not_found
        end
      end

      test "should get versions" do
        get versions_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get photos" do
        get photos_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "photos should run the same number of queries whatever the number of photos" do
        routes = Array.new(4) do |index|
          CragRoute.create!(name: "Route #{index}", crag: @crag, crag_sector: @crag_sector, climbing_type: "sport_climbing", sections: [ { "grade" => "6a" } ])
        end
        add_photo(routes.first)

        assert_constant_query_count(-> { get photos_api_v1_crag_sector_url(@crag_sector), headers: @user_headers }) do
          routes.drop(1).each { |route| add_photo(route) }
        end
        assert_equal 4, response.parsed_body["data"].size
      end

      test "should get videos" do
        get videos_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
      end

      test "should get route_figures" do
        get route_figures_api_v1_crag_sector_url(@crag_sector), headers: @user_headers

        assert_response :success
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

      private

      def add_photo(illustrable)
        photo = Photo.new(illustrable: illustrable, user: users(:normal_user))
        photo.picture.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")
        photo.save!
      end
    end
  end
end
