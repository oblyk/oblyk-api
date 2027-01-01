# frozen_string_literal: true

require "test_helper"
require "support/query_count_helper"

module Api
  module V1
    class DepartmentsControllerTest < ActionDispatch::IntegrationTest
      include QueryCountHelper

      setup do
        @country = countries(:france)
        @department = departments(:drome)
        @headers = api_access_token_headers
      end

      test "should get index" do
        get api_v1_country_departments_url(country_id: @country.code_country), headers: @headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal @country.departments.count, json_response["data"].size
        assert_not json_response["data"].first["attributes"].key?("figures")
        assert_equal @country.name, json_response["included"].first["attributes"]["name"]
      end

      test "index should run the same number of queries whatever the number of departments" do
        request = -> { get api_v1_country_departments_url(country_id: @country.code_country), headers: @headers }

        assert_constant_query_count(request) do
          Department.create!(name: "Ain", slug_name: "ain", department_number: "01", country: @country)
        end
      end

      test "should show department" do
        get api_v1_country_department_url(country_id: @country.code_country, id: @department.department_number), headers: @headers

        assert_response :success
        json_response = response.parsed_body

        attributes = json_response["data"]["attributes"]

        assert_equal @department.name, attributes["name"]
        assert_equal @department.department_number, attributes["department_number"]
        assert_equal @department.towns.count, attributes["towns"].size
        assert_equal @department.crags.count, attributes["figures"]["crags"]["count"]["all"]
        assert_kind_of Array, attributes["guide_book_papers"]
      end

      test "should get route_figures" do
        get route_figures_api_v1_country_department_url(country_id: @country.code_country, id: @department.department_number), headers: @headers

        assert_response :success
      end

      test "should get geo_json" do
        get geo_json_api_v1_country_department_url(country_id: @country.code_country, id: @department.department_number), headers: @headers

        assert_response :success
        json_response = response.parsed_body

        assert_equal "FeatureCollection", json_response["type"]
        assert_kind_of Array, json_response["features"]
      end

      test "should get geo_json with parameters" do
        get geo_json_api_v1_country_department_url(country_id: @country.code_country, id: @department.department_number),
            params: { crags: "true", gyms: "true", minimalistic: "true" },
            headers: @headers

        assert_response :success
      end
    end
  end
end
