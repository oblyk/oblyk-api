# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class GuideBookPapersControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @user = users(:normal_user)
        @crag = crags(:rocher_des_aures)
        @guide_book_paper = guide_book_papers(:guide_book_2024)
        @user_headers = api_headers(user: :normal_user)
        @admin_headers = api_headers(user: :super_admin_user)
      end

      test "should get index" do
        get api_v1_guide_book_papers_url, headers: @user_headers

        assert_response :success
        assert_equal [ 2024, 2020 ], response.parsed_body["data"].map { |guide| guide["attributes"]["publication_year"] }
        assert response.parsed_body["data"].first["attributes"]["attachments"].key?("cover")
      end

      test "index should always be paginated" do
        26.times { GuideBookPaper.create!(name: "Guide", publication_year: 2010) }
        guide_ids = GuideBookPaper.order(publication_year: :desc, id: :asc).ids
        get_ids = lambda do |**params|
          get api_v1_guide_book_papers_url, params: params, headers: @user_headers

          assert_response :success
          response.parsed_body["data"].map { |guide| guide["attributes"]["id"] }
        end

        assert_equal guide_ids.first(25), get_ids.call
        assert_equal guide_ids.drop(25), get_ids.call(page: 2)
        assert_equal guide_ids[2, 2], get_ids.call(page: 2, per_page: 2)
        assert_equal(
          { "current_page" => 2, "total_pages" => (guide_ids.size / 2.0).ceil, "total_count" => guide_ids.size, "next_page" => 3, "prev_page" => 1 },
          response.parsed_body["meta"]
        )
        assert_equal guide_ids, get_ids.call(per_page: 1000)
      end

      test "should get index of the guide books of a crag" do
        get api_v1_guide_book_papers_url, params: { crag_id: crags(:orpierre).id }, headers: @user_headers

        assert_response :success
        assert_equal [ guide_book_papers(:guide_book_2020).id.to_s ], response.parsed_body["data"].pluck("id")
      end

      test "lists should run the same number of queries whatever the number of crags and guide books" do
        add_guide_books(1)
        urls = [
          api_v1_guide_book_papers_url,
          grouped_api_v1_guide_book_papers_url,
          crags_api_v1_guide_book_paper_url(@guide_book_paper),
          alternatives_api_v1_guide_book_paper_url(@guide_book_paper),
          around_api_v1_guide_book_papers_url(lat: @crag.latitude, lng: @crag.longitude, minimalistic_geo_json: true)
        ]

        urls.each do |url|
          assert_constant_query_count(-> { get url, headers: @user_headers }) { add_guide_books(2) }
        end
      end

      test "should get grouped" do
        get grouped_api_v1_guide_book_papers_url, params: { group: "publication_year" }, headers: @user_headers

        assert_response :success
        assert_equal %w[year-2024 year-2020], response.parsed_body.keys
        assert_equal @guide_book_paper.name, response.parsed_body["year-2024"]["guides"].first["name"]

        get grouped_api_v1_guide_book_papers_url, params: { group: "alphabetic", direction: "asc" }, headers: @user_headers

        assert_equal [ "Guide Book 2020", "Guide Book 2024" ], response.parsed_body["G"]["guides"].pluck("name")
      end

      test "should get crags" do
        get crags_api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers

        assert_response :success
        assert_equal [ @crag.name ], response.parsed_body["data"].map { |crag| crag["attributes"]["name"] }
      end

      test "should get crags_figures" do
        get crags_figures_api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers

        assert_response :success
        crag = crags(:rocher_des_aures)
        crag_data = response.parsed_body["crag_with_levels"]["crag-#{crag.id}"]

        assert_equal crag.id, crag_data["crag"]["id"]
        assert_equal crag.app_path, crag_data["crag"]["app_path"]
        assert_equal crag.climbing_types, crag_data["crag"]["climbing_types"]
      end

      test "should show guide_book_paper" do
        @guide_book_paper.update_columns(next_guide_book_paper_id: guide_book_papers(:guide_book_2020).id, user_id: @user.id)
        get api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers

        assert_response :success
        attributes = response.parsed_body["data"]["attributes"]

        assert_equal 1, attributes["crags_count"]
        assert_equal [ { "id" => @crag.id, "name" => @crag.name } ], attributes["crags"]
        assert_equal "Guide Book 2020", attributes["next_guide_book_paper"]["name"]
        assert_equal [ "user" ], response.parsed_body["included"].pluck("type")
      end

      test "should get links" do
        Link.create!(name: "Errata", url: "https://example.com", linkable: @guide_book_paper, user: @user)
        get links_api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers

        assert_response :success
        assert_equal [ "Errata" ], response.parsed_body["data"].map { |link| link["attributes"]["name"] }
        assert_equal [ @user.id.to_s ], response.parsed_body["included"].pluck("id")
      end

      test "should get only the published articles" do
        get articles_api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers

        assert_response :success
        assert_equal [ articles(:article_1).id.to_s ], response.parsed_body["data"].pluck("id")
      end

      test "should get alternatives, without the guide book itself" do
        get alternatives_api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers

        assert_response :success
        alternative = response.parsed_body.first

        assert_equal @crag.name, alternative["crag"]["name"]
        assert_equal [ "Guide Book 2020" ], alternative["guides"].pluck("name")
      end

      test "should create guide_book_paper" do
        assert_difference("GuideBookPaper.count", 1) do
          post api_v1_guide_book_papers_url,
               params: { guide_book_paper: { name: "New Guide Book", publication_year: 2025 } },
               headers: @user_headers, as: :json
        end
        assert_response :success
      end

      test "should update guide_book_paper" do
        patch api_v1_guide_book_paper_url(@guide_book_paper),
              params: { guide_book_paper: { name: "Updated Guide Book" } },
              headers: @user_headers, as: :json

        assert_response :success
        @guide_book_paper.reload

        assert_equal "Updated Guide Book", @guide_book_paper.name
      end

      test "should destroy guide_book_paper by admin" do
        assert_difference("GuideBookPaper.count", -1) do
          delete api_v1_guide_book_paper_url(@guide_book_paper), headers: @admin_headers
        end
        assert_response :success
      end

      test "should not destroy guide_book_paper by normal user" do
        assert_no_difference("GuideBookPaper.count") do
          delete api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers
        end
        assert_response :forbidden
      end

      test "should add crag to guide_book_paper" do
        new_crag = crags(:orpierre)
        assert_difference("GuideBookPaperCrag.count", 1) do
          post add_crag_api_v1_guide_book_paper_url(@guide_book_paper),
               params: { guide_book_paper: { crag_id: new_crag.id } },
               headers: @user_headers, as: :json
        end
        assert_response :success
      end

      test "should remove crag from guide_book_paper" do
        GuideBookPaperCrag.create(guide_book_paper: @guide_book_paper, crag: @crag, user: @user)

        assert_difference("GuideBookPaperCrag.count", -1) do
          delete remove_crag_api_v1_guide_book_paper_url(@guide_book_paper),
                 params: { guide_book_paper: { crag_id: @crag.id } },
                 headers: @user_headers, as: :json
        end
        assert_response :success
      end

      test "should return not found when the crag to remove is not in the guide book" do
        assert_no_difference("GuideBookPaperCrag.count") do
          delete remove_crag_api_v1_guide_book_paper_url(@guide_book_paper),
                 params: { guide_book_paper: { crag_id: crags(:orpierre).id } },
                 headers: @user_headers, as: :json
        end
        assert_response :not_found
      end

      test "should remove cover" do
        delete remove_cover_api_v1_guide_book_paper_url(@guide_book_paper), headers: @user_headers, as: :json

        assert_response :success
        assert_not response.parsed_body["data"]["attributes"]["attachments"]["cover"]["attached"]
      end

      test "should get around" do
        get around_api_v1_guide_book_papers_url,
            params: { lat: 44.44, lng: 5.14, dist: 20 },
            headers: @user_headers

        assert_response :success
        guide = response.parsed_body.find { |around| around["guide"]["name"] == "Guide Book 2020" }

        assert_equal [ @crag.name ], guide["crags_in_area"].pluck("name")
        assert_equal [ crags(:orpierre).name ], guide["crags_out_of_area"].pluck("name")
        assert_equal 2, guide["geo_json"]["features"].size
      end

      private

      # Guide books that cover the crag of the tests and a new one, also covered by the guide book of the tests
      def add_guide_books(count)
        count.times do
          crag = Crag.create!(name: "Crag", rocks: [ "limestone" ], latitude: @crag.latitude, longitude: @crag.longitude, city: "City")
          guide = GuideBookPaper.create!(name: "Guide", publication_year: 2010)
          [ [ guide, @crag ], [ guide, crag ], [ @guide_book_paper, crag ] ].each do |guide_book_paper, covered_crag|
            GuideBookPaperCrag.create!(guide_book_paper: guide_book_paper, crag: covered_crag)
          end
        end
      end
    end
  end
end
