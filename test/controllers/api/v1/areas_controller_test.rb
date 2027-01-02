# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class AreasControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @area = areas(:foret_de_saou)
        @crag = crags(:rocher_des_aures)
        @crag_orpierre = crags(:orpierre)
        @user = users(:normal_user)
        @super_admin = users(:super_admin_user)
        @api_headers = api_headers(user: :normal_user)
      end

      test "should get index" do
        get api_v1_areas_url, headers: @api_headers, as: :json

        assert_response :success
        assert_equal Area.count, response.parsed_body["data"].size
        assert response.parsed_body["data"].first["attributes"]["photo"].key?("illustrable_name")
      end

      test "index should always be paginated" do
        26.times { Area.create!(name: "Area") }
        area_ids = Area.order(:id).ids
        get_ids = lambda do |**params|
          get api_v1_areas_url, params: params, headers: @api_headers

          assert_response :success
          response.parsed_body["data"].map { |area| area["attributes"]["id"] }
        end

        assert_equal area_ids.first(25), get_ids.call
        assert_equal(
          { "current_page" => 1, "total_pages" => 2, "total_count" => area_ids.size, "next_page" => 2, "prev_page" => nil },
          response.parsed_body["meta"]
        )
        assert_equal area_ids.drop(25), get_ids.call(page: 2)
        assert_equal area_ids, get_ids.call(per_page: 1000)
      end

      test "should search areas" do
        with_meilisearch do
          @area.index!
          get search_api_v1_areas_url(query: "Saoû"), headers: @api_headers, as: :json
        end

        assert_response :success
        assert_includes response.parsed_body["data"].map { |hit| hit["attributes"]["id"] }, @area.id
      end

      test "should show area" do
        get api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
        attributes = response.parsed_body["data"]["attributes"]

        assert_equal @area.crags.count, attributes["crags_count"]
        assert_equal [ @crag.name ], attributes["area_crags"].map { |area_crag| area_crag["crag"]["name"] }
        assert_equal @area.crag_routes_count, attributes["routes_figures"]["routes_count"]
      end

      test "should show an area that still has a deleted crag" do
        @crag.update_column(:deleted_at, 1.day.ago)
        get api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
        assert_empty response.parsed_body["data"]["attributes"]["area_crags"]
      end

      test "crags should run the same number of queries whatever the number of crags" do
        assert_constant_query_count(-> { get crags_api_v1_area_url(@area), headers: @api_headers, as: :json }) do
          AreaCrag.create!(area: @area, crag: @crag_orpierre)
        end
        assert_equal 2, response.parsed_body["data"].size
      end

      test "should get crags" do
        get crags_api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
      end

      test "should get crags figures" do
        get crags_figures_api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
        crag = response.parsed_body["crag_with_levels"]["crag-#{@crag.id}"]

        assert_equal @crag.id, crag["crag"]["id"]
        assert_equal @crag.app_path, crag["crag"]["app_path"]
        assert_equal @crag.climbing_types, crag["crag"]["climbing_types"]
        assert_equal @crag.seasons, crag["crag"]["seasons"]
        assert_equal @crag.orientations, crag["crag"]["orientations"]
        assert_operator crag["levels"].size, :>, 0
        assert response.parsed_body["route_figures"]["grade"]["max"]["crag_route"].key?("app_path")
      end

      test "should get guide book papers" do
        get guide_book_papers_api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
        assert_equal @crag.guide_book_papers.ids.sort, response.parsed_body["data"].map { |guide| guide["id"].to_i }.sort
      end

      test "should get geo json" do
        get geo_json_api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
      end

      test "should get photos" do
        get photos_api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :success
      end

      test "should create area" do
        assert_difference("Area.count") do
          post api_v1_areas_url,
               params: { area: { name: "New Area" } },
               headers: @api_headers,
               as: :json
        end
        assert_response :success
      end

      test "should update area" do
        patch api_v1_area_url(@area),
              params: { area: { name: "Updated Name" } },
              headers: @api_headers,
              as: :json

        assert_response :success
        @area.reload

        assert_equal "Updated Name", @area.name
      end

      test "should add crag to area" do
        post add_crag_api_v1_area_url(@area),
             params: { area: { crag_id: @crag_orpierre.id } },
             headers: @api_headers,
             as: :json

        assert_response :success
        assert_equal 2, response.parsed_body["data"]["attributes"]["crags_count"]
      end

      test "should remove crag from area" do
        AreaCrag.create(area: @area, crag: @crag, user: @user)

        delete remove_crag_api_v1_area_url(@area),
               params: { area: { crag_id: @crag.id } },
               headers: @api_headers,
               as: :json

        assert_response :success
      end

      test "should return not found when the crag to remove is not in the area" do
        assert_no_difference("AreaCrag.count") do
          delete remove_crag_api_v1_area_url(@area),
                 params: { area: { crag_id: @crag_orpierre.id } },
                 headers: @api_headers,
                 as: :json
        end

        assert_response :not_found
      end

      test "should not destroy area if not super admin" do
        delete api_v1_area_url(@area), headers: @api_headers, as: :json

        assert_response :forbidden
      end

      test "should destroy area if super admin" do
        super_admin_headers = api_headers(user: :super_admin_user)
        assert_difference("Area.count", -1) do
          delete api_v1_area_url(@area), headers: super_admin_headers, as: :json
        end
        assert_response :success
      end
    end
  end
end
