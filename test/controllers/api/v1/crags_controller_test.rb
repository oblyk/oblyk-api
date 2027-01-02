# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class CragsControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @crag = crags(:rocher_des_aures)
        @user_headers = api_headers(user: :normal_user)
        @admin_headers = api_headers(user: :super_admin_user)

        guide_book_pdfs(:guide_book_pdf_1).pdf_file.attach(
          io: Rails.root.join("test/fixtures/files/test.pdf").open,
          filename: "test.pdf",
          content_type: "application/pdf"
        )
        guide_book_pdfs(:guide_book_pdf_without_user).pdf_file.attach(
          io: Rails.root.join("test/fixtures/files/test.pdf").open,
          filename: "test.pdf",
          content_type: "application/pdf"
        )
      end

      test "should get index" do
        get api_v1_crags_url, headers: @user_headers

        assert_response :success
        attributes = response.parsed_body["data"].first["attributes"]

        assert_equal Crag.count, response.parsed_body["data"].size
        assert_equal %w[cover static_map static_map_banner], attributes["attachments"].keys.sort
        assert_equal 1, attributes["current_user"]["grade_protection"]["level"]
        assert_not attributes.key?("guide_books")
      end

      test "index should always be paginated" do
        add_crags(26)
        crag_ids = Crag.order(:id).ids
        get_ids = lambda do |**params|
          get api_v1_crags_url, params: params, headers: @user_headers

          assert_response :success
          response.parsed_body["data"].map { |crag| crag["attributes"]["id"] }
        end

        assert_equal crag_ids.first(25), get_ids.call
        assert_equal crag_ids.drop(25), get_ids.call(page: 2)
        assert_equal crag_ids[2, 2], get_ids.call(page: 2, per_page: 2)
        assert_equal(
          { "current_page" => 2, "total_pages" => (crag_ids.size / 2.0).ceil, "total_count" => crag_ids.size, "next_page" => 3, "prev_page" => 1 },
          response.parsed_body["meta"]
        )
        assert_equal crag_ids, get_ids.call(per_page: 1000)
      end

      test "index should run the same number of queries whatever the number of crags" do
        assert_constant_query_count(-> { get api_v1_crags_url, headers: @user_headers }) { add_crags(3) }
      end

      test "guide books and areas around should run the same number of queries whatever the number of crags around" do
        requests = [ guide_books_around_api_v1_crag_url(@crag), areas_around_api_v1_crag_url(@crag) ]
        add_crags(1)

        requests.each do |url|
          assert_constant_query_count(-> { get url, headers: @user_headers }) { add_crags(3) }
        end
      end

      test "should get index with geo location" do
        get api_v1_crags_url, params: { latitude: 44.3, longitude: 5.6 }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal "Orpierre - Quiquillon", json_response.first["attributes"]["name"]

        get api_v1_crags_url, params: { latitude: 44.4, longitude: 5.0 }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal "Rocher des Aures", json_response.first["attributes"]["name"]
      end

      test "should search crags" do
        with_meilisearch do
          @crag.index!
          get search_api_v1_crags_url, params: { query: "Rocher" }, headers: @user_headers
        end

        assert_response :success
        assert_includes response.parsed_body["data"].map { |hit| hit["attributes"]["id"] }, @crag.id
      end

      test "should get crags with geo_search" do
        get geo_search_api_v1_crags_url, params: { latitude: 44.31, longitude: 5.49, distance: 10 }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal 1, json_response.size
        assert_equal "Orpierre - Quiquillon", json_response.first["attributes"]["name"]

        get geo_search_api_v1_crags_url, params: { latitude: 44.31, longitude: 5.49, distance: 100 }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_operator json_response.size, :>=, 2
        assert_equal "Orpierre - Quiquillon", json_response.first["attributes"]["name"]
        assert_equal "Rocher des Aures", json_response.second["attributes"]["name"]
      end

      test "should return empty list if no crags near geo_search" do
        get geo_search_api_v1_crags_url, params: { latitude: 0.0, longitude: 0.0, distance: 10 }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal 0, json_response.size
      end

      test "should get random crag" do
        get random_api_v1_crags_url, headers: @user_headers

        assert_response :success
        assert response.parsed_body["data"]["attributes"].key?("guide_books")
      end

      test "should show crag" do
        { @user_headers => 1, api_access_token_headers => 0 }.each do |headers, level|
          get api_v1_crag_url(@crag), headers: headers

          assert_response :success
          attributes = response.parsed_body["data"]["attributes"]

          assert_equal @crag.crag_sectors.ids.sort, attributes["sectors"].pluck("id").sort
          assert_equal @crag.guide_book_papers.count, attributes["guide_books"]["paper_count"]
          assert(%w[all_photos_count all_videos_count link_count articles_count areas photo history].all? { |key| attributes.key?(key) })
          assert_equal level, attributes["current_user"]["grade_protection"]["level"]
          assert_equal level.zero?, attributes["current_user"]["grade_protection"]["need_level_up"]
        end
      end

      test "should create crag" do
        assert_difference("Crag.count") do
          post api_v1_crags_url,
               params: {
                 crag: {
                   name: "New Crag",
                   rocks: [ "limestone" ],
                   latitude: 45.0,
                   longitude: 5.0,
                   city: "Test City"
                 }
               },
               headers: @user_headers,
               as: :json
        end
        assert_response :success
      end

      test "should return unprocessable_content on create failure" do
        assert_no_difference("Crag.count") do
          post api_v1_crags_url,
               params: {
                 crag: {
                   name: ""
                 }
               },
               headers: @user_headers,
               as: :json
        end
        assert_response :unprocessable_content
      end

      test "should update crag" do
        put api_v1_crag_url(@crag),
            params: { crag: { name: "Updated Crag Name" } },
            headers: @user_headers,
            as: :json

        assert_response :success
        @crag.reload

        assert_equal "Updated Crag Name", @crag.name
      end

      test "should return unprocessable_content on update failure" do
        put api_v1_crag_url(@crag),
            params: { crag: { name: "" } },
            headers: @user_headers,
            as: :json

        assert_response :unprocessable_content
      end

      test "should destroy crag" do
        new_crag = Crag.create!(
          name: "To Destroy",
          rocks: [ "granite" ],
          latitude: 46.0,
          longitude: 6.0,
          city: "Destroy City",
          user: users(:normal_user)
        )
        assert_difference("Crag.count", -1) do
          delete api_v1_crag_url(new_crag), headers: @admin_headers, as: :json
        end
        assert_response :success
      end

      test "should advanced search crags" do
        post advanced_search_api_v1_crags_url, headers: @user_headers, as: :json

        assert_response :success
        json_response = response.parsed_body

        assert json_response.key?("route_figures")
        assert json_response.key?("crag_with_levels")
        crag_data = json_response["crag_with_levels"].values.first["crag"]

        assert_kind_of Integer, crag_data["id"]
        assert(%w[app_path climbing_types seasons orientations latitude longitude approaches].all? { |key| crag_data.key?(key) })

        post advanced_search_api_v1_crags_url,
             params: { latitude: 44.4, longitude: 5.0, distance: 20 },
             headers: @user_headers,
             as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal 1, json_response["crag_with_levels"].size
        assert json_response["crag_with_levels"].key?("crag-#{@crag.id}")

        post advanced_search_api_v1_crags_url,
             params: { climbing_type: { sport_climbing: true } },
             headers: @user_headers,
             as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal 2, json_response["crag_with_levels"].size

        post advanced_search_api_v1_crags_url,
             params: { season: { winter: true } },
             headers: @user_headers,
             as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal 2, json_response["crag_with_levels"].size

        post advanced_search_api_v1_crags_url,
             params: { orientation: { south: true } },
             headers: @user_headers,
             as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal 2, json_response["crag_with_levels"].size

        post advanced_search_api_v1_crags_url,
             params: { grade: { min: "6a", max: "6b" } },
             headers: @user_headers,
             as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal 1, json_response["crag_with_levels"].size
        assert json_response["crag_with_levels"].key?("crag-#{@crag.id}")

        post advanced_search_api_v1_crags_url,
             params: { max_approach_time: 10 },
             headers: @user_headers,
             as: :json

        assert_response :success
        json_response = response.parsed_body

        assert_equal 1, json_response["crag_with_levels"].size
        assert json_response["crag_with_levels"].key?("crag-#{@crag.id}")
      end

      test "should get crag versions" do
        get versions_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert json_response.key?("versions")
      end

      test "should get guide books around" do
        get guide_books_around_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        new_guide = GuideBookPaper.create!(name: "Around Guide", user: users(:normal_user))
        GuideBookPaperCrag.create!(guide_book_paper: new_guide, crag: crags(:orpierre))

        get guide_books_around_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal 1, json_response.size
        assert_equal "Around Guide", json_response.first["attributes"]["name"]
      end

      test "should return empty guide books around if none" do
        far_crag = Crag.create!(
          name: "Far Crag",
          latitude: 0,
          longitude: 0,
          city: "Far City",
          rocks: [ "granite" ],
          user: users(:normal_user)
        )
        get guide_books_around_api_v1_crag_url(far_crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal 0, json_response.size
      end

      test "should get areas around" do
        new_area = Area.create!(name: "New Area Around", user: users(:normal_user))
        AreaCrag.create!(area: new_area, crag: crags(:orpierre))

        get areas_around_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal 1, json_response.size
        assert_equal "New Area Around", json_response.first["attributes"]["name"]
      end

      test "should return empty areas around if none" do
        far_crag = Crag.create!(
          name: "Far Crag for Area",
          latitude: 10,
          longitude: 10,
          city: "Far City",
          rocks: [ "granite" ],
          user: users(:normal_user)
        )
        get areas_around_api_v1_crag_url(far_crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_equal 0, json_response.size
      end

      test "should get geo_json" do
        get geo_json_api_v1_crags_url, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        assert json_response.key?("features")
        assert_operator json_response["features"].size, :>=, 2
      end

      test "should get geo_json with minimalistic param" do
        get geo_json_api_v1_crags_url, params: { minimalistic: true }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        assert_operator json_response["features"].size, :>=, 2
      end

      test "should filter geo_json by climbing_style" do
        get geo_json_api_v1_crags_url, params: { climbing_style: "multi_pitch" }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 1, json_response["features"].size
        assert_equal "Orpierre - Quiquillon", json_response["features"].first["properties"]["name"]
      end

      test "should filter geo_json by altitude" do
        get geo_json_api_v1_crags_url, params: { altitude: 700, altitudeSwitch: "above" }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 2, json_response["features"].size

        get geo_json_api_v1_crags_url, params: { altitude: 700, altitudeSwitch: "below" }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 0, json_response["features"].size
      end

      # Falaise orientée uniquement nord-est : elle doit ressortir avec le filtre « est »
      def only_north_east_crag
        crag = crags(:orpierre)
        crag.update_columns(Orientation::LIST.index_with { |orientation| orientation == "north_east" })
        crag
      end

      test "should filter advanced search east orientation with north east crags" do
        crag = only_north_east_crag

        post advanced_search_api_v1_crags_url, params: { orientation: { east: true } }, headers: @user_headers, as: :json

        assert_response :success
        assert_includes response.parsed_body["crag_with_levels"].keys, "crag-#{crag.id}"

        post advanced_search_api_v1_crags_url, params: { orientation: { west: true } }, headers: @user_headers, as: :json

        assert_response :success
        assert_not_includes response.parsed_body["crag_with_levels"].keys, "crag-#{crag.id}"
      end

      test "should filter geo_json east orientation with north east crags" do
        crag = only_north_east_crag

        get geo_json_api_v1_crags_url, params: { orientations: [ "east" ] }, headers: @user_headers

        assert_response :success
        assert_includes response.parsed_body["features"].map { |feature| feature["properties"]["id"] }, crag.id

        get geo_json_api_v1_crags_url, params: { orientations: [ "west" ] }, headers: @user_headers

        assert_response :success
        assert_not_includes response.parsed_body["features"].map { |feature| feature["properties"]["id"] }, crag.id
      end

      test "should filter geo_json by orientations" do
        get geo_json_api_v1_crags_url, params: { orientations: [ "south" ] }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 2, json_response["features"].size

        get geo_json_api_v1_crags_url, params: { orientations: [ "north" ] }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 0, json_response["features"].size
      end

      test "should filter geo_json by grade_range" do
        assert_operator CragRoute.count, :>=, 4

        get geo_json_api_v1_crags_url, params: { gradeRange: [ 45, 52 ] }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 0, json_response["features"].size

        get geo_json_api_v1_crags_url, params: { gradeRange: [ 40, 52 ] }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 2, json_response["features"].size

        get geo_json_api_v1_crags_url, params: { gradeRange: [ 0, 35 ] }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 1, json_response["features"].size
        assert_equal "Rocher des Aures", json_response["features"].first["properties"]["name"]
      end

      test "should get geo_json_around" do
        get geo_json_around_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        features = json_response["features"]

        types = features.map { |f| f["properties"]["type"] }.uniq

        assert_includes types, "Crag"
        assert_includes types, "CragSector"
        assert_includes types, "Park"
        assert_includes types, "Approach"
        assert_includes types, "RockBar"

        crag_features = features.select { |f| f["properties"]["type"] == "Crag" }

        assert(crag_features.any? { |f| f["properties"]["id"] == @crag.id })
      end

      test "should get geo_json_around with minimalistic param" do
        get geo_json_around_api_v1_crag_url(@crag), params: { minimalistic: true }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        features = json_response["features"]

        park_feature = features.find { |f| f["properties"]["type"] == "Park" }

        assert_not park_feature["properties"].key?("description")
      end

      test "should get additional_geo_json_features" do
        get additional_geo_json_features_api_v1_crags_url, params: { ids: [ @crag.id ] }, headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        features = json_response["features"]

        types = features.map { |f| f["properties"]["type"] }.uniq

        assert_includes types, "CragSector"
        assert_includes types, "Park"
        assert_includes types, "Approach"
        assert_includes types, "RockBar"

        assert_not_includes types, "Crag"
      end

      test "should get crag guides" do
        get guides_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal 6, json_response.size

        types = json_response.pluck("guide_type").uniq

        assert_includes types, "GuideBookPaper"
        assert_includes types, "GuideBookPdf"
        assert_includes types, "GuideBookWeb"

        papers = json_response.select { |g| g["guide_type"] == "GuideBookPaper" }

        assert_equal 2, papers.size
        assert_equal "Guide Book 2024", papers.first["guide"]["name"]

        pdfs = json_response.select { |g| g["guide_type"] == "GuideBookPdf" }

        assert_equal 2, pdfs.size
        assert_includes pdfs.map { |pdf| pdf["guide"]["user"]&.fetch("uuid") }, users(:normal_user).uuid
        assert(pdfs.all? { |pdf| pdf["guide"]["pdf_url"].present? })

        webs = json_response.select { |g| g["guide_type"] == "GuideBookWeb" }

        assert_equal 2, webs.size
        assert_includes webs.map { |web| web["guide"]["user"]&.fetch("uuid") }, users(:normal_user).uuid
      end

      test "should get crag photos" do
        photo = Photo.new(
          illustrable: @crag,
          user: users(:normal_user)
        )
        photo.picture.attach(
          io: Rails.root.join("test/fixtures/files/image.jpg").open,
          filename: "image.jpg",
          content_type: "image/jpeg"
        )
        photo.save!

        get photos_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "jsonapi.org", json_response["json_type"]
        assert_equal 1, json_response["data"].size
      end

      test "should get crag videos" do
        get videos_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        data = response.parsed_body["data"]

        assert_equal 2, data.size
        assert_equal [ "user" ], response.parsed_body["included"].pluck("type").uniq
      end

      test "should get crag articles" do
        get articles_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_kind_of Array, json_response
        assert_equal 1, json_response.size
      end

      test "should get crag route_figures" do
        get route_figures_api_v1_crag_url(@crag), headers: @user_headers

        assert_response :success
        json_response = response.parsed_body

        assert json_response.key?("route_count")
      end

      test "should get crags_around" do
        get crags_around_api_v1_crags_url,
            params: { latitude: 44.4, longitude: 5.0, distance: 100 },
            headers: @user_headers

        assert_response :success
        json_response = response.parsed_body["data"]

        assert_kind_of Array, json_response
        assert_operator json_response.size, :>=, 1
      end

      test "should advanced search crags with a get request" do
        get advanced_search_api_v1_crags_url(orientation: { north: "false", south: "true" }), headers: api_access_token_headers

        assert_response :success
        from_get = response.parsed_body

        post advanced_search_api_v1_crags_url, params: { orientation: { north: false, south: true } }, headers: api_access_token_headers, as: :json

        assert_predicate from_get["crag_with_levels"], :present?
        assert_equal response.parsed_body["crag_with_levels"], from_get["crag_with_levels"]
      end

      test "should limit the radius of searches around a point" do
        [ geo_search_api_v1_crags_url, crags_around_api_v1_crags_url ].each do |url|
          radius = nil
          search = lambda do |_latitude, _longitude, distance|
            radius = distance
            Crag.none
          end
          Crag.stub(:geo_search, search) do
            get url, params: { latitude: 44.4, longitude: 5.0, distance: 20_000 }, headers: api_access_token_headers
          end

          assert_response :success
          assert_equal 100, radius
        end
      end

      private

      # Crags next to the crag of the tests, each one with a guide book and an area
      def add_crags(count)
        count.times do
          crag = Crag.create!(name: "Crag", rocks: [ "limestone" ], latitude: @crag.latitude, longitude: @crag.longitude, city: "City")
          GuideBookPaperCrag.create!(crag: crag, guide_book_paper: GuideBookPaper.create!(name: "Guide"))
          AreaCrag.create!(crag: crag, area: Area.create!(name: "Area"))
        end
      end
    end
  end
end
