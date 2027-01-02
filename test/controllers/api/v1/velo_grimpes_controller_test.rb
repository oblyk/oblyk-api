# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class VeloGrimpesControllerTest < ActionDispatch::IntegrationTest
      setup do
        @api_headers = api_access_token_headers
      end

      test "should get oblyk_get_id with velo grimpe crags" do
        mock_response = Minitest::Mock.new
        mock_response.expect :body, [ { "id" => 12, "name" => "Falaise A" } ].to_json

        RestClient.stub :get, lambda { |_url, options|
          assert_equal({ oblyk_id: 42 }, options[:params])
          mock_response
        } do
          get oblyk_get_id_api_v1_velo_grimpes_url(crag_id: 42), headers: @api_headers
        end

        assert_response :success
        json = response.parsed_body

        assert_equal 1, json.size
        assert_equal 12, json.first["id"]
        assert_equal "Falaise A", json.first["name"]
        assert_equal "https://www.velogrimpe.fr/falaise.php?falaise_id=12", json.first["link"]
        assert_mock mock_response
      end

      test "should return bad gateway when velo grimpe api fails" do
        RestClient.stub :get, ->(_url, _options) { raise RestClient::InternalServerError } do
          get oblyk_get_id_api_v1_velo_grimpes_url(crag_id: 42), headers: @api_headers
        end

        assert_response :bad_gateway
      end

      test "should return unauthorized without api access token" do
        RestClient.stub :get, ->(_url, _options) { flunk "RestClient should not be called" } do
          get oblyk_get_id_api_v1_velo_grimpes_url(crag_id: 42)
        end

        assert_response :unauthorized
      end
    end
  end
end
