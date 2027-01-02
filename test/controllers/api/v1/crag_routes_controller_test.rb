# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class CragRoutesControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @crag = crags(:rocher_des_aures)
        @crag_route = crag_routes(:route_one)
        @crag_route_tow = crag_routes(:route_two)
        @user_headers = api_headers(user: :normal_user)
        @admin_headers = api_headers(user: :super_admin_user)
      end

      test "should get index" do
        get api_v1_crag_crag_routes_url(@crag), headers: @user_headers

        assert_response :success
      end

      test "index should give the total, except when all the routes are asked" do
        get api_v1_crag_crag_routes_url(@crag), params: { page_limit: 2 }, headers: @user_headers

        assert_equal 2, response.parsed_body["data"].size
        assert_equal(
          { "current_page" => 1, "total_pages" => 2, "total_count" => 3, "next_page" => 2, "prev_page" => nil },
          response.parsed_body["meta"]
        )

        get api_v1_crag_crag_routes_url(@crag), params: { page: "all" }, headers: @user_headers

        assert_equal 3, response.parsed_body["data"].size
        assert_not response.parsed_body.key?("meta")
      end

      test "should get index ordered by difficulty_asc" do
        get api_v1_crag_crag_routes_url(@crag), params: { order_by: "difficulty_asc", page: "all" }, headers: @user_headers

        assert_response :success

        body = response.parsed_body["data"]
        route_ids = body.map { |route| route["id"].to_i }

        assert_equal [
          crag_routes(:multi_pitch_route).id,
          crag_routes(:route_one).id,
          crag_routes(:route_two).id
        ], route_ids
      end

      test "should get index ordered by note" do
        get api_v1_crag_sector_crag_routes_url(@crag_route_tow.crag_sector), params: { order_by: "note", page: "all" }, headers: @user_headers

        assert_response :success

        body = response.parsed_body["data"]
        route_ids = body.map { |route| route["id"].to_i }

        assert_equal [
          crag_routes(:route_two).id
        ], route_ids
      end

      test "should get index ordered by popularity" do
        get api_v1_area_crag_routes_url(areas(:foret_de_saou)), params: { order_by: "popularity", page: "all" }, headers: @user_headers

        assert_response :success

        body = response.parsed_body["data"]
        route_ids = body.map { |route| route["id"].to_i }

        assert_equal [
          crag_routes(:multi_pitch_route).id,
          crag_routes(:route_one).id,
          crag_routes(:route_two).id
        ], route_ids
      end

      test "should get index ordered by name" do
        get api_v1_crag_routes_url(crag_id: @crag.id), params: { order_by: "name", page: "all" }, headers: @user_headers

        assert_response :success

        body = response.parsed_body["data"]
        route_ids = body.map { |route| route["id"].to_i }

        assert_equal [
          crag_routes(:multi_pitch_route).id,
          crag_routes(:route_one).id,
          crag_routes(:route_two).id
        ], route_ids
      end

      test "should show crag_route" do
        attributes = show_attributes(@user_headers)

        assert_equal @crag_route.sections, attributes["sections"]
        assert_equal @crag_route.grade_to_s, attributes["grade_to_s"]
        assert_not attributes["masked"]
        assert(%w[versions_count link_count alert_count ascent_comments history photo].all? { |key| attributes.key?(key) })

        crag = response.parsed_body["included"].find { |item| item["type"] == "crag" }["attributes"]

        assert_equal %w[cover static_map static_map_banner], crag["attachments"].keys.sort
        assert_equal({ "level" => 1, "required_level" => 1, "need_level_up" => false }, crag["current_user"]["grade_protection"])
      end

      test "show and random should hide the grades, including those of the sections, from visitors" do
        [ api_v1_crag_route_url(@crag_route), random_api_v1_crag_routes_url ].each do |url|
          get url, headers: api_access_token_headers

          assert_response :success
          attributes = response.parsed_body["data"]["attributes"]

          assert attributes["masked"]
          assert_nil attributes["grade_gap"]
          assert_not_empty attributes["sections"]
          assert(attributes["sections"].all? { |section| section["grade"].nil? && section["grade_value"].nil? && section["climbing_type"].present? })
        end
      end

      test "suggested_routes should hide the grades of a crag that requires a declaration" do
        @crag.update_column(:grade_protection_level, 2)
        suggested = -> { response.parsed_body["data"].find { |route| route["id"].to_i == crag_routes(:multi_pitch_route).id }["attributes"] }

        get suggested_routes_api_v1_crag_routes_url, headers: @user_headers

        assert suggested.call["masked"]

        UserCragDeclaration.create!(user: users(:normal_user), crag: @crag, declaration_system: "honour")
        get suggested_routes_api_v1_crag_routes_url, headers: @user_headers

        assert_not suggested.call["masked"]
        assert_not_nil suggested.call["grade_gap"]
      end

      test "index should run the same number of queries whatever the number of routes" do
        request = -> { get api_v1_crag_crag_routes_url(@crag), params: { page: "all" }, headers: @user_headers }

        assert_constant_query_count(request) do
          sector = CragSector.create!(name: "New sector", crag: @crag, latitude: 44.4, longitude: 5)
          3.times { |index| CragRoute.create!(name: "Route #{index}", crag: @crag, crag_sector: sector, climbing_type: "sport_climbing", sections: [ { "grade" => "6a" } ]) }
        end
      end

      test "should get versions" do
        get versions_api_v1_crag_route_url(@crag_route), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert json_response.key?("versions")
      end

      test "should get crag_route photos" do
        photo = Photo.new(
          illustrable: @crag_route,
          user: users(:normal_user)
        )
        photo.picture.attach(
          io: Rails.root.join("test/fixtures/files/image.jpg").open,
          filename: "image.jpg",
          content_type: "image/jpeg"
        )
        photo.save!

        get photos_api_v1_crag_route_url(@crag_route), headers: @user_headers

        assert_response :success
        attributes = response.parsed_body["data"].sole["attributes"]

        assert_equal "CragRoute", attributes["illustrable"]["type"]
        assert_equal @crag.app_path, attributes["illustrable"]["crag"]["app_path"]
        assert attributes["attachments"]["picture"]["attached"]
      end

      test "should get videos" do
        get videos_api_v1_crag_route_url(@crag_route), headers: @user_headers

        assert_response :success
        data = response.parsed_body["data"]

        assert_equal [ videos(:video_route).id ], data.pluck("id").map(&:to_i)
      end

      test "should get random crag_route" do
        get random_api_v1_crag_routes_url, headers: @user_headers

        assert_response :success
        assert response.parsed_body["data"]["attributes"].key?("sections")
      end

      test "route of a deleted crag should not be found" do
        @crag.destroy

        [ api_v1_crag_route_url(@crag_route), photos_api_v1_crag_route_url(@crag_route) ].each do |url|
          get url, headers: @user_headers

          assert_response :not_found
        end
      end

      test "random should ignore the routes of deleted crags" do
        @crag.destroy
        get random_api_v1_crag_routes_url, headers: @user_headers

        assert_response :success
        assert_equal crag_routes(:petit_ange).id, response.parsed_body["data"]["attributes"]["id"]
      end

      test "should search crag_routes" do
        with_meilisearch do
          @crag_route.index!
          get search_api_v1_crag_routes_url, params: { query: "Route" }, headers: @user_headers
        end

        assert_response :success
        assert_includes response.parsed_body["data"].map { |hit| hit["attributes"]["id"] }, @crag_route.id
      end

      test "should search crag_routes in crag_sectors" do
        with_meilisearch do
          @crag_route_tow.index!
          get search_api_v1_crag_routes_url(crag_sector_id: @crag_route_tow.crag_sector.id), params: { query: "Route" }, headers: @user_headers
        end

        assert_response :success
        assert_includes response.parsed_body["data"].map { |hit| hit["attributes"]["id"] }, @crag_route_tow.id
      end

      test "should search crag_routes in crag" do
        with_meilisearch do
          @crag_route.index!
          get search_api_v1_crag_crag_routes_url(@crag), params: { query: "Route" }, headers: @user_headers
        end

        assert_response :success
        assert_includes response.parsed_body["data"].map { |hit| hit["attributes"]["id"] }, @crag_route.id
      end

      test "should search by grades globally" do
        get search_by_grades_api_v1_crag_routes_url, params: { grade: "7c" }, headers: @user_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert_equal 2, body.length
      end

      test "should obfuscate route grade in search by grades when not logged in" do
        get search_by_grades_api_v1_crag_routes_url, params: { grade: "7c" }, headers: api_access_token_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert body.all? { |route| route["attributes"]["grade_to_s"].nil? && route["attributes"]["masked"] }
      end

      test "should return no content if grade parameter is missing" do
        get search_by_grades_api_v1_crag_routes_url, headers: @user_headers

        assert_response :no_content
      end

      test "should search by grades for a crag" do
        get search_by_grades_api_v1_crag_crag_routes_url(@crag), params: { grade: "6a+" }, headers: @user_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert_equal 2, body.length
      end

      test "should search by grades for a sector" do
        sector = crag_sectors(:sector_one)
        get search_by_grades_api_v1_crag_sector_crag_routes_url(sector), params: { grade: "7c" }, headers: @user_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert_equal 1, body.length
        assert_equal crag_routes(:route_two).id, body.first["id"].to_i
      end

      test "should search by grades for an area" do
        area = areas(:foret_de_saou)
        get search_by_grades_api_v1_area_crag_routes_url(area), params: { grade: "6a+" }, headers: @user_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert_equal 2, body.length
      end

      test "should search by grade range" do
        get search_by_grades_api_v1_crag_crag_routes_url(@crag), params: { grade: "6a 7c" }, headers: @user_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert_equal 3, body.length
      end

      test "should search by level" do
        get search_by_grades_api_v1_crag_crag_routes_url(@crag), params: { grade: "6" }, headers: @user_headers

        assert_response :success
        body = response.parsed_body["data"]

        assert_equal 2, body.length
      end

      test "should get suggested_routes" do
        get suggested_routes_api_v1_crag_routes_url, headers: @user_headers

        assert_response :success

        body = response.parsed_body["data"]
        route_ids = body.map { |route| route["id"].to_i }

        assert_includes route_ids, crag_routes(:multi_pitch_route).id
        assert_not_includes route_ids, crag_routes(:route_one).id
        assert_not_includes route_ids, crag_routes(:route_two).id
        assert_not_includes route_ids, crag_routes(:petit_ange).id
      end

      test "should not get suggested_routes without session" do
        get suggested_routes_api_v1_crag_routes_url, headers: api_access_token_headers

        assert_response :unauthorized
      end

      test "should create crag_route" do
        assert_difference("CragRoute.count") do
          post api_v1_crag_crag_routes_url(@crag),
               params: {
                 crag_route: {
                   name: "New Route",
                   crag_id: @crag.id,
                   climbing_type: "sport_climbing",
                   sections: [ { grade: "6a", height: 20 } ]
                 }
               },
               headers: @user_headers,
               as: :json
        end
        assert_response :success
      end

      test "should return unprocessable_content on create failure" do
        assert_no_difference("CragRoute.count") do
          post api_v1_crag_crag_routes_url(@crag),
               params: {
                 crag_route: {
                   name: "",
                   crag_id: @crag.id,
                   climbing_type: "sport_climbing",
                   sections: [ { grade: "6a", height: 20 } ]
                 }
               },
               headers: @user_headers,
               as: :json
        end
        assert_response :unprocessable_content
      end

      test "should update crag_route" do
        put api_v1_crag_route_url(@crag_route),
            params: { crag_route: { name: "Updated Route Name" } },
            headers: @user_headers,
            as: :json

        assert_response :success
        @crag_route.reload

        assert_equal "Updated Route Name", @crag_route.name
      end

      test "should return unprocessable_content on update failure" do
        put api_v1_crag_route_url(@crag_route),
            params: { crag_route: { name: "" } },
            headers: @user_headers,
            as: :json

        assert_response :unprocessable_content
      end

      test "should destroy crag_route" do
        assert_difference("CragRoute.count", -1) do
          delete api_v1_crag_route_url(@crag_route), headers: @admin_headers, as: :json
        end
        assert_response :success
      end

      test "show should hide the reviews of private log books" do
        ascent = ascent_crag_routes(:crag_ascent_one)
        ascent.update_columns(comment: "Great route", note: 5, private_comment: false)
        author = ascent.user

        author.update_columns(public_profile: true, public_outdoor_ascents: true)

        assert_equal [ "Great route" ], reviews(api_access_token_headers)

        author.update_columns(public_profile: false, public_outdoor_ascents: true)

        assert_empty reviews(api_access_token_headers)
        assert_equal [ "Great route" ], reviews(@admin_headers)

        author.update_columns(public_profile: true, public_outdoor_ascents: false)

        assert_empty reviews(api_access_token_headers)
        assert_empty reviews(@admin_headers), "the follow request is not accepted"
        assert_equal [ "Great route" ], reviews(@user_headers), "their author"

        follows(:follow_user_to_user_pending).update_column :accepted_at, Time.current

        assert_equal [ "Great route" ], reviews(@admin_headers), "a follower"
      end

      def reviews(headers)
        show_attributes(headers)["ascent_comments"].pluck("comment")
      end

      def show_attributes(headers)
        get api_v1_crag_route_url(@crag_route), headers: headers

        assert_response :success
        response.parsed_body["data"]["attributes"]
      end

      test "should always paginate routes for third parties" do
        request = -> { get api_v1_crag_crag_routes_url(@crag), params: { page: "all" }, headers: api_access_token_headers(organization: :public_orga) }

        request.call

        assert_not response.parsed_body.key?("meta")

        with_internal_organizations(organizations(:oblyk_orga)) { request.call }

        assert_response :success
        assert_equal 1, response.parsed_body["meta"]["current_page"]
      end
    end
  end
end
