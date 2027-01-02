# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class TownsControllerTest < ActionDispatch::IntegrationTest
      include ActiveJob::TestHelper
      include QueryCountHelper

      setup do
        @town = towns(:valence)
        @town.update_column(:updated_at, town_json_objects(:valence_json).version_date)
        @headers = api_access_token_headers
      end

      test "should search towns" do
        with_meilisearch do
          @town.index!
          get search_api_v1_towns_url(query: "Valence"), headers: @headers
        end

        assert_response :success
        json_response = response.parsed_body

        assert_kind_of Hash, json_response
        assert(json_response["data"].any? { |w| w["attributes"]["name"] == "Valence" })
      end

      test "should get towns by geo search" do
        get geo_search_api_v1_towns_url(latitude: 44.93, longitude: 4.89), headers: @headers

        assert_response :success
        json_response = response.parsed_body

        assert_includes json_response["data"].map { |town| town["attributes"]["name"] }, "Valence"
        assert_equal %w[country department], json_response["included"].pluck("type").sort
      end

      test "geo search should run the same number of queries whatever the number of towns" do
        request = -> { get geo_search_api_v1_towns_url(latitude: 44.93, longitude: 4.89), headers: @headers }

        assert_constant_query_count(request) do
          country = Country.create!(name: "Suisse", slug_name: "suisse", code_country: "ch")
          department = Department.create!(name: "Vaud", slug_name: "vaud", department_number: "VD", country: country)
          Town.create!(name: "Voisine", slug_name: "voisine", latitude: 44.93, longitude: 4.89, population: 10, department: department)
        end
      end

      test "should show town with its stored version" do
        attributes = nil
        assert_no_enqueued_jobs { attributes = show_town(@town) }

        assert_equal @town.name, attributes["name"]
        assert_equal 30, attributes["dist"]
        assert_equal 12, attributes["crags"]["crag_count_around"]
        assert_equal [], attributes["guide_book_papers"]
        assert_equal town_json_objects(:valence_json).version_date, Time.zone.parse(attributes["date_version"])
        assert_equal @town.department.app_path, response.parsed_body["included"].find { |item| item["type"] == "department" }["attributes"]["app_path"]
      end

      test "should show the outdated version and refresh it later" do
        @town.update_column(:updated_at, 1.hour.from_now)

        assert_enqueued_with(job: HistorizeTownJob, args: [ @town.id ]) do
          assert_equal 12, show_town(@town)["crags"]["crag_count_around"]
        end
      end

      test "should compute a town without stored version and store it later" do
        town = towns(:beaufort)

        assert_enqueued_with(job: HistorizeTownJob, args: [ town.id ]) do
          attributes = show_town(town)

          assert_equal town.default_dist, attributes["dist"]
          assert_equal %w[around nearest nearest_dist], attributes["gyms"].keys.sort
        end
      end

      test "should compute another distance without storing it" do
        assert_no_enqueued_jobs do
          assert_equal 20, show_town(@town, dist: 20)["dist"]
          assert_equal Town::MAX_DIST, show_town(@town, dist: 20_000)["dist"]
        end
      end

      test "should return 404 for non-existent town" do
        get api_v1_town_url("non-existent-town"), headers: @headers

        assert_response :not_found
      end

      test "should get geo_json" do
        get geo_json_api_v1_town_url(@town.slug_name), headers: @headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        assert_kind_of Array, json_response["features"]
      end

      test "should get geo_json with parameters" do
        get geo_json_api_v1_town_url(@town.slug_name),
            params: { minimalistic: "true", dist: 20 },
            headers: @headers

        assert_response :success
      end

      test "should limit the radius of searches around a town" do
        radius = nil
        search = lambda do |_latitude, _longitude, distance|
          radius = distance
          Town.none
        end
        Town.stub(:geo_search, search) do
          get geo_search_api_v1_towns_url, params: { latitude: 44.9, longitude: 4.8, dist: 20_000 }, headers: api_access_token_headers
        end

        assert_response :success
        assert_equal 100, radius
      end

      private

      def show_town(town, params = {})
        get api_v1_town_url(town.slug_name), params: params, headers: @headers

        assert_response :success
        response.parsed_body["data"]["attributes"]
      end
    end
  end
end
