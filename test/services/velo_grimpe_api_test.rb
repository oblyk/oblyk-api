# frozen_string_literal: true

require "test_helper"

class VeloGrimpeApiTest < ActiveSupport::TestCase
  OBLYK_GET_ID_URL = "https://velogrimpe.fr/api/public/oblyk-get-id.php"

  setup do
    @previous_authorization = ENV.fetch("VELO_GRIMPE_AUTHORIZATION", nil)
    ENV["VELO_GRIMPE_AUTHORIZATION"] = "velo-grimpe-token"
  end

  teardown do
    ENV["VELO_GRIMPE_AUTHORIZATION"] = @previous_authorization
  end

  test "oblyk_get_id calls velo grimpe api with authorization and oblyk_id" do
    mock_response = Minitest::Mock.new
    mock_response.expect :body, [].to_json

    expected_options = {
      Authorization: "velo-grimpe-token",
      params: { oblyk_id: 42 }
    }

    RestClient.stub :get, lambda { |url, options|
      assert_equal OBLYK_GET_ID_URL, url
      assert_equal expected_options, options
      mock_response
    } do
      VeloGrimpeApi.oblyk_get_id(42)
    end

    assert_mock mock_response
  end

  test "oblyk_get_id returns velo grimpe crags with link" do
    mock_response = Minitest::Mock.new
    mock_response.expect :body, [ { "id" => 12, "name" => "Falaise A" }, { "id" => 34, "name" => "Falaise B" } ].to_json

    RestClient.stub :get, ->(_url, _options) { mock_response } do
      result = VeloGrimpeApi.oblyk_get_id(42)

      assert_equal 2, result.size
      assert_equal "Falaise A", result.first["name"]
      assert_equal "https://www.velogrimpe.fr/falaise.php?falaise_id=12", result.first["link"]
      assert_equal "https://www.velogrimpe.fr/falaise.php?falaise_id=34", result.last["link"]
    end
  end

  test "oblyk_get_id returns empty array when velo grimpe has no crag" do
    mock_response = Minitest::Mock.new
    mock_response.expect :body, [].to_json

    RestClient.stub :get, ->(_url, _options) { mock_response } do
      assert_empty VeloGrimpeApi.oblyk_get_id(42)
    end
  end

  test "oblyk_get_id returns nil when RestClient raises ExceptionWithResponse" do
    RestClient.stub :get, ->(_url, _options) { raise RestClient::Unauthorized } do
      assert_nil VeloGrimpeApi.oblyk_get_id(42)
    end
  end

  test "oblyk_get_id returns nil when an error occurs" do
    RestClient.stub :get, ->(_url, _options) { raise StandardError } do
      assert_nil VeloGrimpeApi.oblyk_get_id(42)
    end
  end

  test "oblyk_get_id returns nil when response body is not valid JSON" do
    mock_response = Minitest::Mock.new
    mock_response.expect :body, "<html>Error</html>"

    RestClient.stub :get, ->(_url, _options) { mock_response } do
      assert_nil VeloGrimpeApi.oblyk_get_id(42)
    end
  end
end
